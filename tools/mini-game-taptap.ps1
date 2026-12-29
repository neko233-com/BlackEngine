#requires -Version 7.5
# Independent trusted TapTap mini-game exporter. Produces a NEW local export
# directory only: no uploads, no IDE hooks, no WebView fallback, no writes to
# user project files outside the chosen new output directory.
param(
    [Parameter(Mandatory)][string]$Project,
    [string]$OutDir,
    [string]$AppId,
    [ValidateSet('auto','metal','webgpu','webgl2')][string]$GraphicsBackend='auto',
    [switch]$Serve,
    [switch]$WriteAssetPlan = $true,
    [ValidateRange(0,65535)][int]$ServePort=0,
    [string[]]$Macros=@()
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
$wang=Get-Wang
Assert-BeWasmHost $wang
. "$PSScriptRoot/player-boundary.ps1"
$engine=Split-Path $PSScriptRoot
# Canonical optional SDK macro registry (docs/sdk-macros.md, packages/blackengine-sdk/src/Macros.wang).
$knownMacros=@('SDK_ALIPAY','SDK_GOOGLE_PLAY','SDK_IOS','SDK_MINIGAME_WX','SDK_PHONE_LOGIN','SDK_TAPTAP','SDK_TENCENT','SDK_WWISE')
$tapTapMacros=@('SDK_TAPTAP')
$forbiddenCredential='(?i)(appsecret|client[_-]?secret|clienttoken|accesstoken|auth[_-]?token|apikey|privatekey|password|authorization\s*:)'

function Check-Path([string]$Path) {
    $item=Get-Item -Force -LiteralPath $Path
    if ($item.LinkType) { throw "Linked TapTap input: $Path" }
    for ($dir=$item.FullName; $dir; $dir=[IO.Path]::GetDirectoryName($dir)) {
        if ([IO.File]::GetAttributes($dir) -band [IO.FileAttributes]::ReparsePoint) { throw "Linked TapTap path: $dir" }
    }
}
function Remove-Scratch([IO.DirectoryInfo]$Dir,[string]$Parent) {
    $actual=Get-Item -LiteralPath $Dir.FullName -Force
    if ($actual.Parent.FullName -ne $Parent -or $actual.Name -cnotmatch '^be-taptap-[a-zA-Z0-9.]+$' -or
        $actual.FullName -cne $Dir.FullName -or $actual.LinkType -or
        $actual.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Unexpected TapTap scratch path' }
    $actual.Delete($true)
}
function Assert-Macros([string[]]$List) {
    $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($macro in $List) {
        if ($macro -cnotin $knownMacros) { throw "unknown_macro:$macro" }
        if ($macro -cnotin $tapTapMacros) { throw "incompatible_platform:${macro}:taptap" }
        if (!$seen.Add($macro)) { throw "duplicate_macro:$macro" }
    }
    return @($seen | Sort-Object -CaseSensitive)
}
function Resolve-MacroTokens([string[]]$SettingsMacros,[string[]]$CliMacros) {
    $enabled=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($macro in $SettingsMacros) {
        if ($macro -cnotin $knownMacros) { throw "unknown_macro:$macro" }
        [void]$enabled.Add($macro)
    }
    foreach ($token in $CliMacros) {
        $disable=$token.StartsWith('!') -or $token.StartsWith('-')
        $name=if ($disable) { $token.Substring(1) } else { $token }
        if ($name -cnotin $knownMacros) { throw "unknown_macro:$name" }
        if ($disable) { [void]$enabled.Remove($name) }
        else {
            if ($enabled.Contains($name)) { throw "duplicate_macro:$name" }
            [void]$enabled.Add($name)
        }
    }
    return Assert-Macros @($enabled)
}
function Convert-JsonElement([Text.Json.JsonElement]$Element) {
    switch ($Element.ValueKind) {
        ([Text.Json.JsonValueKind]::Object) {
            $out=[ordered]@{}
            foreach ($prop in $Element.EnumerateObject()) {
                if ($out.Contains($prop.Name)) { throw "Duplicate mini-game setting: $($prop.Name)" }
                $out[$prop.Name]=Convert-JsonElement $prop.Value
            }
            return $out
        }
        ([Text.Json.JsonValueKind]::Array) {
            $out=@()
            foreach ($item in $Element.EnumerateArray()) { $out+=, (Convert-JsonElement $item) }
            return $out
        }
        ([Text.Json.JsonValueKind]::String) { return $Element.GetString() }
        ([Text.Json.JsonValueKind]::Number) { return $Element.GetDouble() }
        ([Text.Json.JsonValueKind]::True) { return $true }
        ([Text.Json.JsonValueKind]::False) { return $false }
        ([Text.Json.JsonValueKind]::Null) { return $null }
        default { throw 'Unsupported JSON value in minigame.settings.json' }
    }
}
function Resolve-TapTapProfile([string]$File,[hashtable]$Defaults) {
    $rawText=''
    if ([IO.Path]::Exists($File)) {
        Check-Path $File
        $item=Get-Item -LiteralPath $File -Force
        if ($item.PSIsContainer -or $item.Length -gt 8192) { throw 'Oversize minigame.settings.json' }
        $rawText=[IO.File]::ReadAllText($File)
    }
    $doc=[Text.Json.JsonDocument]::Parse($rawText.Trim() -eq '' ? '{}' : $rawText,
        [Text.Json.JsonDocumentOptions]@{MaxDepth=12;AllowTrailingCommas=$false;CommentHandling=[Text.Json.JsonCommentHandling]::Disallow})
    try {
        $root=$doc.RootElement
        if ($root.ValueKind -ne [Text.Json.JsonValueKind]::Object) { throw 'Invalid minigame.settings.json' }
        $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        foreach ($prop in $root.EnumerateObject()) {
            if (!$seen.Add($prop.Name)) { throw "Duplicate mini-game setting: $($prop.Name)" }
            if ($prop.Name -cnotin @('taptap','wechat','douyin')) { throw "Unexpected mini-game platform: $($prop.Name)" }
        }
        $tapElement=[Text.Json.JsonElement]::new()
        $hasTap=$root.TryGetProperty('taptap',[ref]$tapElement)
        $source=@{}
        if ($hasTap) {
            if ($tapElement.ValueKind -eq [Text.Json.JsonValueKind]::String) {
                $source=@{appid=$tapElement.GetString()}
            } elseif ($tapElement.ValueKind -eq [Text.Json.JsonValueKind]::Object) {
                $allowed=@('appid','title','backend','orientation','macros','showStatusBar','resizable',
                    'networkTimeout','ui','remote','devServer','hd')
                $fields=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
                foreach ($prop in $tapElement.EnumerateObject()) {
                    if (!$fields.Add($prop.Name)) { throw "Duplicate mini-game setting: $($prop.Name)" }
                    if ($prop.Name -cnotin $allowed) { throw "Unknown taptap setting: $($prop.Name)" }
                    $source[$prop.Name]=Convert-JsonElement $prop.Value
                }
            } else { throw 'Invalid taptap settings: expected AppId string or object' }
        }
    } finally { $doc.Dispose() }
    $profile=@{}
    foreach ($name in $Defaults.Keys) { $profile[$name]=$Defaults[$name] }
    if ($source.ContainsKey('appid')) {
        if ($source['appid'] -isnot [string] -or $source['appid'] -cmatch $forbiddenCredential) { throw 'Invalid TapTap AppId' }
        $profile['appid']=$source['appid']
    }
    if ($Defaults.ContainsKey('appid') -and $Defaults['appid']) {
        if ($profile.ContainsKey('appid') -and $profile['appid'] -and $profile['appid'] -cne $Defaults['appid']) {
            throw 'AppId conflicts with minigame.settings.json'
        }
        $profile['appid']=$Defaults['appid']
    }
    if ($source.ContainsKey('backend')) {
        if ($source['backend'] -isnot [string]) { throw 'Invalid taptap backend' }
        $profile['backend']=$source['backend'].ToLowerInvariant()
    }
    if ($Defaults.ContainsKey('backend')) {
        if ($profile.ContainsKey('backend') -and $profile['backend'] -and $profile['backend'] -cne $Defaults['backend']) {
            throw 'GraphicsBackend conflicts with minigame.settings.json'
        }
        $profile['backend']=$Defaults['backend']
    }
    if (!$profile.ContainsKey('backend') -or !$profile['backend']) { $profile['backend']='auto' }
    if ($profile['backend'] -cnotin @('auto','metal','webgpu','webgl2')) {
        throw "Unsupported TapTap graphics backend: $($profile['backend'])"
    }
    if ($source.ContainsKey('title')) {
        if ($source['title'] -isnot [string] -or $source['title'].Trim().Length -lt 1 -or
            $source['title'].Length -gt 80 -or $source['title'] -match '[\p{Cc}]') { throw 'Invalid title' }
        $profile['title']=$source['title']
    }
    if ($source.ContainsKey('orientation')) {
        if ($source['orientation'] -cnotin @('landscape','portrait')) { throw 'Invalid taptap orientation' }
        $profile['orientation']=$source['orientation']
    }
    $profile['macros']=if ($source.ContainsKey('macros')) { @($source['macros']) } else { @() }
    foreach ($key in 'showStatusBar','resizable','hd') {
        if ($source.ContainsKey($key)) {
            if ($source[$key] -isnot [bool]) { throw "Invalid taptap setting: $key" }
            $profile[$key]=$source[$key]
        }
    }
    foreach ($key in 'networkTimeout','ui','remote','devServer') {
        if ($source.ContainsKey($key)) { $profile[$key]=$source[$key] }
    }
    if ($profile['appid']) {
        if ($profile['appid'] -cnotmatch '\A(?:[0-9]{6,20}|tap[A-Za-z0-9]{6,32})\z' -or $profile['appid'] -cmatch $forbiddenCredential) {
            throw 'Invalid TapTap AppId'
        }
    }
    return $profile
}

if ($PSBoundParameters.ContainsKey('AppId') -and $AppId -cmatch $forbiddenCredential) { throw 'Forbidden credential string in AppId' }
foreach ($token in $Macros) {
    if ($token -cmatch $forbiddenCredential) { throw 'Forbidden credential string in Macros' }
}
$Project=(Get-Item -LiteralPath $Project -Force).FullName
Check-Path $Project
$identity=& "$PSScriptRoot/player-identity.ps1" -Project $Project -RequireGraph
$postDigest=$null
$post=& "$PSScriptRoot/read-post-settings.ps1" -Project $Project -Digest ([ref]$postDigest)
$settings=& "$PSScriptRoot/read-game-settings.ps1" -Project $Project
$group=if ($settings.palette) {'night'} else {'main'}
$plan=& "$PSScriptRoot/cook-graph.ps1" -Graph "$Project/assets/game.graph.json" -Project $Project -AssetGroup $group -Platform taptap
$meta=Get-Content -LiteralPath "$Project/blackengine.project.json" -Raw | ConvertFrom-Json -AsHashtable -DateKind String
if ($meta['template'] -cne 'demo2d' -or $meta['gameplay'] -cnotin @('src/gameplay.wang','src/GamePlay.wang') -or
    $meta['scene'] -cne 'assets/main.scene' -or $plan.Selected.scene -cne $plan.MainScene) {
    throw 'TapTap mini-game export requires a demo2d gameplay project using assets/main.scene'
}
$fx=& "$PSScriptRoot/read-particle-settings.ps1" -Project $Project -Sprites
if ($fx -and $fx.enabled) { throw 'TapTap mini-game export cannot include enabled particle emitters' }
Check-Path $plan.MainScene
Check-Path $plan.Selected.texture
if ($plan.Selected['audio']) { Check-Path $plan.Selected.audio }
$scene=& "$PSScriptRoot/read-scene.ps1" -Scene $plan.MainScene
if ($scene.nodes.Where({$_.mesh -clike '*.glb'},'First').Count) { throw 'TapTap sprite scenes cannot reference 3D model assets' }

$defaults=@{title=$identity.title;width=$settings.width;height=$settings.height;backend=$GraphicsBackend;macros=$macros}
if ($PSBoundParameters.ContainsKey('AppId')) { $defaults['appid']=$AppId }
$profile=Resolve-TapTapProfile "$Project/minigame.settings.json" $defaults
$GraphicsBackend=$profile['backend']
$AppId=if ($profile['appid']) { [string]$profile['appid'] } else { $null }
$settingsMacros=@($profile['macros'])
$hasMacroOverride=($settingsMacros.Count -gt 0 -or $Macros.Count -gt 0)
$resolvedMacros=@(Resolve-MacroTokens $settingsMacros $Macros)
$devServer=$null
if ($profile.ContainsKey('devServer') -and $null -ne $profile['devServer']) {
    if ($profile['devServer'] -is [bool]) { $devServer=@{enabled=$profile['devServer'];port=6570} }
    elseif ($profile['devServer'] -is [System.Collections.IDictionary]) { $devServer=$profile['devServer'] }
    else { throw 'Invalid devServer setting' }
}
$serveEnabled=[bool]$Serve -or $ServePort -gt 0 -or ($null -ne $devServer -and [bool]$devServer['enabled'])
$servePortValue=if ($ServePort -gt 0) { $ServePort } elseif ($null -ne $devServer -and $devServer['port']) { [int]$devServer['port'] } else { 6570 }
if ($serveEnabled -and !$profile.ContainsKey('remote')) { throw 'devServer/-Serve requires platform remote assets configuration' }

$build=[IO.Path]::Combine($Project,'build')
if (!$PSBoundParameters.ContainsKey('OutDir')) {
    $OutDir=Join-Path $build "taptap-$([guid]::NewGuid().ToString('N'))"
}
if ([string]::IsNullOrWhiteSpace($OutDir)) { throw 'Choose a new TapTap mini-game output directory' }
$dest=[IO.Path]::TrimEndingDirectorySeparator($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutDir))
if ([IO.Path]::Exists($dest)) { throw 'Choose a new TapTap mini-game output directory' }
$parent=[IO.Path]::GetDirectoryName($dest)
if ($parent -eq $build -and ![IO.Path]::Exists($build)) { $null=[IO.Directory]::CreateDirectory($build) }
Check-Path $parent
$relative=[IO.Path]::GetRelativePath($Project,$dest).Replace('\','/')
if (!$relative.StartsWith('../') -and ![IO.Path]::IsPathRooted($relative) -and !$relative.StartsWith('build/')) {
    throw 'In-project TapTap mini-game output must be under build/'
}

$before=& "$PSScriptRoot/reload-schema.ps1" -Source "$Project/src" -PackageRoot $Project
$work=[IO.Directory]::CreateTempSubdirectory('be-taptap-')
$tempRoot=[IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetFullPath([IO.Path]::GetTempPath()))
try {
    $stage=$work.FullName
    $null=[IO.Directory]::CreateDirectory("$stage/src")
    Copy-Item -LiteralPath "$engine/wang.toml" -Destination $stage
    $entry="$stage/src/PlayerGeometry.wang"
    [IO.File]::WriteAllText($entry,'@Version("1")'+[char]10+'fn main() {}'+[char]10)
    & "$PSScriptRoot/stage-game.ps1" -Project $Project -Stage $stage -Entry $entry -GameplayOnly -Speed $settings.speed
    $after=& "$PSScriptRoot/reload-schema.ps1" -Source "$stage/src/project" -PackageRoot $stage
    if ($before.Digest -cne $after.Digest -or $before.Schema -cne $after.Schema) { throw 'Gameplay changed during TapTap export' }
    $texture="$stage/atlas.betex"
    foreach ($dep in $plan.Inputs.Keys) { Check-Path $dep }
    [IO.File]::Copy($plan.TextureCook.path,$texture)
    $null=& "$PSScriptRoot/update-player.ps1" -Texture -Sprites -ValidatePayload ([IO.File]::ReadAllBytes($texture))
    if ($plan.Selected['audio']) {
        [IO.File]::Copy($plan.Assets[$plan.Slots[$plan.Group].audio].Path,"$stage/audio.beaudio")
    }
    [IO.File]::Copy($plan.MainScene,"$stage/main.scene")
    if ($profile['hd'] -ne $false) {
        $hdMini="$Project/assets/hd/mini"
        $hdManifest="$hdMini/manifest.json"
        if ([IO.Path]::Exists($hdManifest)) {
            Check-Path $hdManifest
            if ((Get-Item -LiteralPath $hdManifest).Length -gt 4096) { throw 'Oversize mini-game HD manifest' }
            $hdMeta=Get-Content -LiteralPath $hdManifest -Raw | ConvertFrom-Json -AsHashtable -DateKind String
            if ($hdMeta['format'] -cne 'be.hdmini/1' -or $hdMeta['layers'] -isnot [long] -or
                $hdMeta['layers'] -lt 1 -or $hdMeta['layers'] -gt 64 -or
                !$hdMeta.Contains('files') -or @($hdMeta['files']).Count -ne $hdMeta['layers']) {
                throw 'Invalid mini-game HD manifest'
            }
            $hdStage="$stage/hd"
            $null=[IO.Directory]::CreateDirectory($hdStage)
            $index=0
            foreach ($name in @($hdMeta['files'])) {
                if ($name -isnot [string] -or $name -cnotmatch '^[0-9]+\.(png|jpg)$' -or $name -cnotmatch "^$index\.") {
                    throw 'Invalid mini-game HD file name'
                }
                $src="$hdMini/$name"
                Check-Path $src
                $item=Get-Item -LiteralPath $src
                if ($item.PSIsContainer -or $item.Length -le 0 -or $item.Length -gt 8MB) { throw 'Invalid mini-game HD layer file' }
                Copy-Item -LiteralPath $src -Destination "$hdStage/$name"
                $index++
            }
            [IO.File]::Copy($hdManifest,"$hdStage/manifest.json")
        } elseif ([IO.Path]::Exists("$Project/assets/hd/hd.bin")) {
            throw 'HD layers need a cooked mini-game pack: create assets/hd/mini/manifest.json (be.hdmini/1 PNG/JPEG layers) first'
        }
    }
    $moduleReport=& "$PSScriptRoot/platform-modules.ps1" -Action Activate -Project $Project -Platform taptap -OutDir "$stage/module" | ConvertFrom-Json
    if (!$moduleReport.activated -and $moduleReport.reason -ceq 'disabled') { throw 'Platform module disabled: taptap' }
    if (!$moduleReport.activated -or $moduleReport.module -cne 'taptap-minigame') { throw 'TapTap platform module activation failed' }

    # Optional SDK macro gate: only enabled adapters are staged, compiled and packaged.
    $sdkParams=@{Project="$Project/blackengine.project.json";Platform='taptap';StageDir="$stage/sdk"}
    if ($hasMacroOverride) {
        $sdkParams['Macros']=if ($resolvedMacros.Count) { @($resolvedMacros) } else { @($knownMacros | ForEach-Object { "!$_" }) }
    }
    $sdkRaw=& "$PSScriptRoot/sdk-macros.ps1" @sdkParams
    $sdkResult=$sdkRaw | ConvertFrom-Json -AsHashtable
    if (!$sdkResult['ok'] -or $sdkResult['platform'] -cne 'taptap') { throw "TapTap SDK macro gate failed: $($sdkResult['error'])" }
    $macros=@($sdkResult['enabled'])
    $sdkFeatures=[ordered]@{platform=$sdkResult['platform'];buildKind=$sdkResult['buildKind'];
        mask=[int64]$sdkResult['mask'];fullMask=[int64]$sdkResult['fullMask'];
        canonical=[string]$sdkResult['canonical'];enabled=$macros;adapters=@($sdkResult['adapters'])}
    [IO.File]::WriteAllText("$stage/sdk/feature-config.json",($sdkFeatures | ConvertTo-Json -Compress -Depth 8))

    $options=[ordered]@{platform='taptap';applicationId=$identity.applicationId;backend=$GraphicsBackend;
        appid=$AppId;title=$profile['title'];width=$profile['width'];height=$profile['height'];
        macros=$macros;sdkFeatures=$sdkFeatures;post=$post;writeAssetPlan=[bool]$WriteAssetPlan}
    foreach ($key in 'orientation','showStatusBar','resizable','networkTimeout','ui','remote','hd') {
        if ($profile.ContainsKey($key) -and $null -ne $profile[$key]) { $options[$key]=$profile[$key] }
    }
    if ($serveEnabled) { $options['devServer']=@{enabled=$true;port=$servePortValue} }
    [IO.File]::WriteAllText("$stage/export.json",($options | ConvertTo-Json -Compress -Depth 16))
    $logger=& "$PSScriptRoot/read-logger-settings.ps1" -Project $Project
    $compile=& "$engine/web/compile-game.ps1" -DebugConsole:$logger.DebugConsole -LoggerMask $logger.mask -Wang $wang -Stage $stage -Entry $entry -Sprites -MiniGame -Width $profile.width -Height $profile.height
    if ($LASTEXITCODE) { throw "TapTap mini-game compile failed: $compile" }

    Check-Path $parent
    $bundle=New-Item -ItemType Directory -Path (Join-Path $parent ('be-taptap-'+[guid]::NewGuid().ToString('N')))
    try {
        $assembly=& node "$engine/platforms/taptap-minigame/package-taptap.mjs" $stage $bundle.FullName 2>&1
        if ($LASTEXITCODE) { throw (($assembly | Out-String).Trim()) }
        $result=$assembly | ConvertFrom-Json -AsHashtable
        $finalDigest=$null
        $null=& "$PSScriptRoot/read-post-settings.ps1" -Project $Project -Digest ([ref]$finalDigest)
        if ($finalDigest -cne $postDigest) { throw 'assets/post.json changed during TapTap export' }
        Assert-BePlayerTree $bundle.FullName -NoSources
        [IO.Directory]::Move($bundle.FullName,$dest)
        $scenario=if ($GraphicsBackend -in @('auto','webgpu','metal','webgl2')) { $GraphicsBackend } else { 'auto' }
        $simRaw=& node "$engine/platforms/taptap-minigame/verify-host.mjs" $dest $scenario 2>&1
        if ($LASTEXITCODE) { throw (($simRaw | Out-String).Trim()) }
        $sim=$simRaw | ConvertFrom-Json -AsHashtable
        $evidenceDir=Join-Path $dest 'evidence'
        $null=[IO.Directory]::CreateDirectory($evidenceDir)
        $exportEvidence=[ordered]@{
            ok=$true
            format='be.taptap-export-evidence/1'
            platform='taptap'
            runtime='hybrid-aot+wanglib'
            applicationId=$identity.applicationId
            title=$profile['title']
            backend=$GraphicsBackend
            appid=$AppId
            localOnly=($null -eq $AppId)
            macros=@($macros)
            graphicsPriority=@('metal','webgpu','webgl2')
            output=$dest
            manifest=$result
            uploads=$false
            ideHooks=$false
            webViewFallback=$false
            deviceVerified=$false
        }
        [IO.File]::WriteAllText((Join-Path $evidenceDir 'export.json'),($exportEvidence | ConvertTo-Json -Depth 12))
        [IO.File]::WriteAllText((Join-Path $evidenceDir 'simulated-host.json'),($sim | ConvertTo-Json -Depth 12))
        $remoteDir=Join-Path $dest 'remote'
        if ($serveEnabled -and !(Test-Path -LiteralPath $remoteDir -PathType Container)) {
            throw 'devServer/-Serve requires exported remote/ assets'
        }
        [ordered]@{
            ok=$true
            platform='taptap'
            output=$dest
            export=$exportEvidence
            simulatedHost=$sim
            deviceVerified=$false
        } | ConvertTo-Json -Compress -Depth 12
        if ($serveEnabled) {
            Write-Host ''
            Write-Host "Serving TapTap remote assets: http://127.0.0.1:$servePortValue/ ($remoteDir)"
            Write-Host 'Local simulated CDN only; Ctrl+C stops the server.'
            & "$PSScriptRoot/hot-server.ps1" -Root $remoteDir -Mode static -Port $servePortValue -Quiet
        }
    } finally {
        if ([IO.Directory]::Exists($bundle.FullName)) { Remove-Scratch $bundle $parent }
    }
} finally { Remove-Scratch $work $tempRoot }
