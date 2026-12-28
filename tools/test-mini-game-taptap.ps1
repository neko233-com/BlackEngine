#requires -Version 7.5
# Headless TapTap export verification on a disposable template project copy.
# No IDE login, no uploads, no real device claims, no user project writes.
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=[IO.Directory]::CreateDirectory("$PSScriptRoot/../build/mini-games/taptap-$([guid]::NewGuid().ToString('N'))")
$project=Join-Path $root.FullName '小岛 TapTap'
$module="$PSScriptRoot/../platforms/taptap-minigame"
$exporter="$PSScriptRoot/mini-game-taptap.ps1"
$forbidden='(?i)(appsecret|client[_-]?secret|clienttoken|accesstoken|auth[_-]?token|apikey|privatekey|password|authorization\s*)'
$exports=@()
$rejections=0
function Refuse([scriptblock]$Action,[string]$Pattern) {
    try { $null=& $Action } catch {
        if ($_.Exception.Message -notmatch $Pattern) { throw "Unexpected rejection for /$Pattern/: $($_.Exception.Message)" }
        $script:rejections++
        return
    }
    throw "Accepted unexpected TapTap configuration: $Pattern"
}
function Recompute-Digest([string]$Dir,[hashtable]$Files) {
    $hash=[Security.Cryptography.SHA256]::Create()
    $paths=[string[]]@($Files.Keys)
    [Array]::Sort($paths,[StringComparer]::Ordinal)
    try {
        foreach ($path in $paths) {
            $data=[IO.File]::ReadAllBytes((Join-Path $Dir $path))
            if ($data.Length -ne [int]$Files[$path].size) { throw "Manifest size mismatch: $path" }
            $hex=([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($data))).ToLowerInvariant()
            if ($hex -cne $Files[$path].sha256) { throw "Manifest digest mismatch: $path" }
            $null=$hash.TransformBlock([Text.Encoding]::UTF8.GetBytes("$path`:$($data.Length):"),0,
                [Text.Encoding]::UTF8.GetByteCount("$path`:$($data.Length):"),$null,0)
            $null=$hash.TransformBlock($data,0,$data.Length,$null,0)
        }
        $null=$hash.TransformFinalBlock([byte[]]::new(0),0,0)
        return ([Convert]::ToHexString($hash.Hash)).ToLowerInvariant()
    } finally { $hash.Dispose() }
}
function Check-Export([string]$Name,[hashtable]$Param,[string]$ExpectedBackend,[bool]$ExpectRender,[string[]]$ExpectedMacros=@()) {
    $out=Join-Path $root.FullName "export-$Name"
    $raw=@(& $exporter -Project $project -OutDir $out @Param)
    if ($LASTEXITCODE -ne 0 -or $raw.Count -ne 1) { throw "Invalid TapTap export output for $Name" }
    $report=($raw[0] | Out-String).Trim() | ConvertFrom-Json -AsHashtable
    if ($report['ok'] -ne $true -or $report['platform'] -cne 'taptap' -or $report['deviceVerified'] -ne $false -or
        $report['output'] -cne $out) { throw "Invalid TapTap export report: $Name" }
    if ($report['export']['deviceVerified'] -ne $false -or $report['simulatedHost']['deviceVerified'] -ne $false -or
        $report['simulatedHost']['host'] -cne 'simulated') { throw "Unexpected verification claim: $Name" }
    $manifestPath=Join-Path $out 'taptap.manifest.json'
    $manifest=Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json -AsHashtable -Depth 32
    if ($manifest['format'] -cne 'be.taptap-export/1' -or $manifest['platform'] -cne 'taptap' -or
        $manifest['runtime'] -cne 'hybrid-aot+wanglib' -or $manifest['backend'] -cne $ExpectedBackend -or
        $manifest['deviceVerified'] -ne $false -or $manifest['uploads'] -ne $false -or
        $manifest['ideHooks'] -ne $false -or $manifest['webViewFallback'] -ne $false) {
        throw "Invalid TapTap export manifest fields: $Name"
    }
    if (@($manifest['graphicsPriority']) -join ',' -cne 'metal,webgpu,webgl2') { throw 'Missing graphics priority' }
    $expectedCanonical=@($ExpectedMacros | Sort-Object -CaseSensitive) -join ','
    if (@($manifest['macros']) -join ',' -cne $expectedCanonical) {
        throw "Unexpected TapTap SDK macros in $Name"
    }
    $sdk=$manifest['sdkFeatures']
    $expectedAdapters=if ($ExpectedMacros -ccontains 'SDK_TAPTAP') { @('SdkTapTap.wang') } else { @() }
    $expectedMask=if ($ExpectedMacros -ccontains 'SDK_TAPTAP') { 32 } else { 0 }
    if ($sdk['platform'] -cne 'taptap' -or $sdk['buildKind'] -cne 'minigame' -or
        [int64]$sdk['mask'] -ne $expectedMask -or [string]$sdk['canonical'] -cne $expectedCanonical -or
        (@($sdk['enabled']) -join ',') -cne $expectedCanonical -or
        (@($sdk['adapters']) -join ',') -cne ($expectedAdapters -join ',')) {
        throw "Invalid TapTap SDK feature gate in $Name"
    }
    $sdkFiles=@(Get-ChildItem -LiteralPath (Join-Path $out 'sdk') -File | ForEach-Object { $_.Name } | Sort-Object)
    $expectedSdkFiles=@('feature-config.json')
    if (($sdkFiles -join ',') -cne ($expectedSdkFiles -join ',')) {
        throw "Unexpected SDK sources or missing runtime configuration in $Name"
    }
    $postPath="$PSScriptRoot/../minigame/runtime/post.js"
    $postHash=(Get-FileHash -LiteralPath $postPath -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($manifest['sharedPost']['path'] -cne 'post.js' -or $manifest['sharedPost']['sha256'] -cne $postHash -or
        (Get-FileHash -LiteralPath (Join-Path $out 'post.js') -Algorithm SHA256).Hash.ToLowerInvariant() -cne $postHash) {
        throw "post.js is not the shared runtime copy: $Name"
    }
    if ((Recompute-Digest $out $manifest['files']) -cne $manifest['sha256']) { throw "Export digest mismatch: $Name" }
    if (!(Test-Path -LiteralPath (Join-Path $out 'platform-skills/taptap-minigame/SKILL.md') -PathType Leaf) -or
        !(Test-Path -LiteralPath (Join-Path $out 'evidence/export.json') -PathType Leaf) -or
        !(Test-Path -LiteralPath (Join-Path $out 'evidence/simulated-host.json') -PathType Leaf)) {
        throw "Missing module skill or separate evidence files: $Name"
    }
    $exportEvidence=Get-Content -LiteralPath (Join-Path $out 'evidence/export.json') -Raw | ConvertFrom-Json -AsHashtable
    $simEvidence=Get-Content -LiteralPath (Join-Path $out 'evidence/simulated-host.json') -Raw | ConvertFrom-Json -AsHashtable
    if ($exportEvidence.ContainsKey('simulatedHost') -or $simEvidence.ContainsKey('export') -or
        $exportEvidence['deviceVerified'] -ne $false -or $simEvidence['deviceVerified'] -ne $false) {
        throw "Export and simulated host evidence not recorded separately: $Name"
    }
    if ($simEvidence['renderLoopVerified'] -ne $ExpectRender -or $simEvidence['sharedPostSha256'] -cne $postHash) {
        throw "Unexpected simulated host evidence: $Name"
    }
    $gameJs=Get-Content -LiteralPath (Join-Path $out 'game.js') -Raw
    if ($gameJs -notmatch "\.start\(tap,game,config" -or $gameJs -match 'document\.|webview|<html|eval\(') {
        throw "Invalid TapTap host entry: $Name"
    }
    foreach ($file in Get-ChildItem -LiteralPath $out -Recurse -File) {
        if ($file.Extension -in @('.png','.jpg','.wav','.bin','.wasm')) { continue }
        $text=[IO.File]::ReadAllText($file.FullName)
        if ($text -cmatch $forbidden) { throw "Forbidden credential string in $($file.Name): $Name" }
    }
    if ($Name -eq 'webgpu' -and (Test-Path -LiteralPath (Join-Path $out 'webgl2.js'))) {
        throw 'Explicit WebGPU export must not include webgl2.js'
    }
    $script:exports+=@([ordered]@{name=$Name;backend=$ExpectedBackend;files=$manifest['files'].Count;
        bytes=$manifest['bytes'];sha256=$manifest['sha256'];macros=$manifest['macros'];
        simulatedBackend=$simEvidence['selectedBackend'];renderLoopVerified=$ExpectRender;deviceVerified=$false})
}

try {
    $null=& "$PSScriptRoot/templates.ps1" -Action Create -Id demo2d -ScenePreset gameplay -Project $project
    $metaFile=Join-Path $project 'blackengine.project.json'
    $sourceHash=(Get-FileHash -LiteralPath "$project/src/gameplay.wang").Hash
    $ids=Join-Path $project 'minigame.settings.json'

    # Module resolution via all aliases and required capabilities.
    $moduleMeta=Get-Content -LiteralPath (Join-Path $module 'module.json') -Raw | ConvertFrom-Json -AsHashtable
    $aliases=@($moduleMeta['aliases'])
    $missingAliases=@(@('taptap','taptapMiniGame','taptap-minigame') | Where-Object { $_ -cnotin $aliases })
    if ($moduleMeta['id'] -cne 'taptap-minigame' -or $moduleMeta['platform'] -cne 'taptap' -or
        $moduleMeta['runtime'] -cne 'hybrid-aot+wanglib' -or $missingAliases.Count -gt 0) {
        throw 'Invalid TapTap platform module.json'
    }
    foreach ($cap in 'tt-canvas','webgpu','webgl2','touch-framework','wanglib-hot-update') {
        if ($cap -cnotin @($moduleMeta['capabilities'])) { throw "Missing TapTap capability: $cap" }
    }
    foreach ($alias in 'taptap','taptapMiniGame','taptap-minigame') {
        $resolved=& "$PSScriptRoot/platform-modules.ps1" -Action Resolve -Project $project -Platform $alias | ConvertFrom-Json
        if (!$resolved.activated -or $resolved.module -cne 'taptap-minigame' -or
            $resolved.skill.path -cnotlike '*platforms/taptap-minigame/SKILL.md') {
            throw "TapTap module resolution failed for alias: $alias"
        }
    }
    $meta=Get-Content -LiteralPath $metaFile -Raw | ConvertFrom-Json -AsHashtable
    $meta['platformModules']=@{taptap=$false}
    [IO.File]::WriteAllText($metaFile,($meta | ConvertTo-Json -Depth 8))
    $disabled=& "$PSScriptRoot/platform-modules.ps1" -Action Resolve -Project $project -Platform taptap | ConvertFrom-Json
    if ($disabled.activated -or $disabled.reason -cne 'disabled') { throw 'TapTap platform module disable check failed' }
    Refuse { & $exporter -Project $project -OutDir (Join-Path $root.FullName 'disabled') } 'Platform module disabled: taptap'
    $meta.Remove('platformModules')
    [IO.File]::WriteAllText($metaFile,($meta | ConvertTo-Json -Depth 8))

    # Macro gate + identity rejection paths.
    Refuse { & $exporter -Project $project -Macros @('SDK_FAKE') } 'unknown_macro:SDK_FAKE'
    Refuse { & $exporter -Project $project -Macros @('SDK_TAPTAP','SDK_TAPTAP') } 'duplicate_macro:SDK_TAPTAP'
    Refuse { & $exporter -Project $project -Macros @('SDK_MINIGAME_WX') } 'incompatible_platform:SDK_MINIGAME_WX:taptap'
    Refuse { & $exporter -Project $project -Macros @('SDK_WWISE') } 'incompatible_platform:SDK_WWISE:taptap'
    Refuse { & $exporter -Project $project -AppId 'appSecret:123' } 'Forbidden credential string|Invalid TapTap AppId'
    Refuse { & $exporter -Project $project -OutDir $project } 'new TapTap mini-game output directory'
    [IO.File]::WriteAllText($ids,'{"taptap":{"macros":["SDK_FAKE"]}}')
    Refuse { & $exporter -Project $project } 'unknown_macro:SDK_FAKE'
    [IO.File]::WriteAllText($ids,'{"taptap":{"appid":"123456789","macros":["SDK_TAPTAP"]}}')
    Refuse { & $exporter -Project $project -AppId '987654321' } 'AppId conflicts'
    [IO.File]::Delete($ids)
    $meta['macros']=@('SDK_MINIGAME_WX')
    [IO.File]::WriteAllText($metaFile,($meta | ConvertTo-Json -Depth 8))
    Refuse { & $exporter -Project $project } 'incompatible_platform:SDK_MINIGAME_WX:taptap'
    $meta.Remove('macros')
    [IO.File]::WriteAllText($metaFile,($meta | ConvertTo-Json -Depth 8))
    [IO.File]::WriteAllText("$project/assets/particles.json",'{"format":"blackengine.particles/1","enabled":true,"canvas":true,"seed":233,"count":48,"life":48,"interval":24,"x":0,"y":1000,"z":0,"rgb":"FFB84D"}')
    Refuse { & $exporter -Project $project } 'enabled particle'
    [IO.File]::Delete("$project/assets/particles.json")

    # Acceptance: auto priority, explicit WebGPU, explicit Metal, explicit WebGL2.
    Check-Export 'auto' @{AppId='123456789';Macros=@('SDK_TAPTAP')} 'auto' $true @('SDK_TAPTAP')
    Check-Export 'webgpu' @{GraphicsBackend='webgpu'} 'webgpu' $true @()
    Check-Export 'metal' @{GraphicsBackend='metal';Macros=@('SDK_TAPTAP','!SDK_TAPTAP','SDK_TAPTAP')} 'metal' $true @('SDK_TAPTAP')
    Check-Export 'webgl2' @{GraphicsBackend='webgl2';Macros=@('!SDK_TAPTAP')} 'webgl2' $false @()
    if ($sourceHash -ne (Get-FileHash -LiteralPath "$project/src/gameplay.wang").Hash) { throw 'Template gameplay source edited' }
    if (Test-Path -LiteralPath "$project/.local-cdn-server") { throw 'TapTap export wrote into project CDN root' }
    if (Test-Path -LiteralPath "$project/.opencode/skills/taptap-minigame") { throw 'TapTap export materialized skills inside user project' }
    [ordered]@{ok=$true;module='taptap-minigame';exports=$exports;rejections=$rejections;deviceVerified=$false} |
        ConvertTo-Json -Compress -Depth 8
} finally {
    if ($root.Exists) { $root.Delete($true) }
}
