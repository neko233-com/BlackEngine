#requires -Version 7.7
param([switch]$Stage,[string]$WangExe)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=Split-Path $PSScriptRoot
$tool="$PSScriptRoot/desktop-distribution.ps1"
function Assert-Rejected([scriptblock]$Run,[string]$Expected){
    try { $null=& $Run } catch { if ($_.Exception.Message -notlike "$Expected*") { throw }; return }
    throw "Expected $Expected"
}
function Assert-WangNotice($Plan) {
    if (@($Plan.files -ceq 'licenses/Wang-MIT.txt').Count -ne 1 -or 'licenses/Wang-MIT.txt' -cin $Plan.inputs) {
        throw "Missing dedicated Wang licence in $($Plan.target) $($Plan.profile)"
    }
}
foreach ($target in 'windows-x64','macos-arm64','linux-x64') {
    $plan=& $tool -Target $target | ConvertFrom-Json
    $extensionTemplates=@('Extensions','EditorApi') | ForEach-Object {"editor/examples/hot-extensions/$_.wang"}
    $extensionTemplates+=@('editor/examples/cdn/cdn.json','editor/examples/cdn/machine.json',
        'editor/examples/BuildConfigs/mini.json','editor/examples/BuildConfigs/offline.json','editor/examples/BuildConfigs/release.json')
    foreach ($template in $extensionTemplates) {
        if ($template -cnotin $plan.files) {throw "Missing trusted extension template $template"}
    }
    $ext=if ($target -like 'windows-*') {'.exe'} else {''}
    if ($plan.target -cne $target -or $plan.launcher -cne "bootstrap/$target/bin/Editor$ext" -or
        $plan.files -cnotcontains $plan.launcher -or $plan.files -cnotcontains "bootstrap/$target/bin/DesktopRuntimeProbe$ext" -or
        $plan.files -match '\.(ps1|psd1|psm1)$|(^|/)(pwsh|powershell)(\.exe)?$' -or
        $plan.files -cnotcontains 'templates/demos.lock.json' -or $plan.files -cnotcontains 'tools/downloads.lock.json' -or
        $plan.profile -cne 'Full' -or $plan.files -match '(^|/)(tests?|build|dist)/|\.test\.wang|\.(pmx|pmd|fbx)$' -or $plan.install) {
        throw "Bad Full plan for $target"
    }
    $full=& $tool -Target $target -Profile Full | ConvertFrom-Json
    foreach($file in 'platforms/runtime.lock.json','tools/native/export/PlayerEmbed.cpp','tools/android/android-toolchain.json','editor/tools/play/Strokes.wang.in') {
        if ($file -cnotin $plan.files) {throw "Missing authoring file: $file"}
    }
    if ("be$ext" -cnotin $plan.files -or 'tools/downloads.lock.json' -cnotin $plan.files -or 'tools/native/inputs.txt' -cnotin $plan.files) {
        throw "Native CLI missing from $target"
    }
    if ($plan.files -match '^bootstrap/[^/]+/blackengine-wang-|^fonts/|^sdk/(ios|android|mobile)/|blackengine-(android|ios)-wang-.+\.zip$|/pwsh(\.exe)?$' -or @($plan.files -match '\.ttf$').Count -ne 2) {
        throw 'Unexpected compiler, duplicate fonts or mobile runtime in Full'
    }
    foreach($file in 'src/tools/Live2DInspect.wang',
        'src/tools/Live2DBake.wang','tools/live2d/Live2DView.java',
        'tools/live2d/AndroidBridge.inc','tools/live2d/Live2DView.swift','tools/live2d/AppleBridge.inc',
        'tools/live2d/Live2DDraw.c','tools/live2d/Live2DDraw.h',
        'packages/BlackEngine-Live2D/wang.toml','packages/BlackEngine-Live2D/src/Live2D.wang',
        'packages/BlackEngine-Live2D/src/Document.wang','web/live2d.mjs',
        'editor/src/Live2DHost.wang','src/graphics/Live2DGL.wang','packages/BlackEngine-Live2D/src/Native.wang'){
        if($file -cnotin $full.files){throw "Unexpected Live2D package selection $file for $target"}
    }
    foreach ($file in 'packages/asset-library/src/ArtImport.wang',
        'packages/asset-library/src/UnrealPackage.wang','packages/asset-library/src/Gzip.wang','packages/asset-library/simd-policy/src/SimdPolicy.wang','packages/wang-obj/src/lib.wang'){
        if($file -cnotin $full.files){throw "Missing art importer $file for $target"}
    }
    if (!$full.withModel -or !$full.withDownloader -or !$full.apps.model -or !$full.apps.fetch) {throw "Incomplete Full tools for $target"}
    $slim=& $tool -Target $target -Profile Full -WithModel:$false -WithDownloader:$false | ConvertFrom-Json
    foreach ($variant in $full,$slim) {
        Assert-WangNotice $variant
        if ($variant.files -match '(^|/)(config-worker|remote-server|remote-build|remote-build-artifact)(\.ps1|\.exe)?$|/RemoteBuildServer\.wang$') {
            throw "Unexpected Worker host in $target"
        }
        if ($variant.files -match '\.(ps1|psd1|psm1)$') {throw "Unexpected shell files for $target"}
        if ('src/core/BuildVariant.wang' -cnotin $variant.files -or 'editor/examples/build-variants.json' -cnotin $variant.files){
            throw "Missing build variants in $target"
        }
        if ($variant.files -match '^(Projects/|examples/|templates/(previews|sources)/|assets/(sprites|models/))|/(Pet|Reef|Dungeon)(\.exe)?$|\.apk$') {throw 'Bundled game in desktop distribution'}
        foreach($module in 'tools/native/Desktop.wang','tools/native/export/WebEntry.wang.in','tools/native/export/Bridge.h','tools/native/export/PlayerConfig.java.in'){
            if($module -cnotin $variant.inputs){throw "Missing native build input: $module"}
        }
        if('editor/tools/play/Worker.wang' -cnotin $variant.inputs -or 'editor/wang-release.json' -cnotin $variant.inputs){
            throw "Missing Editor or SDK release metadata in $target $($variant.profile)"
        }
        $windowsFull=$target -ceq 'windows-x64' -and $variant.profile -ceq 'Full'
        foreach ($sdkFile in 'sdk/windows-x64/wang_embed.lib','sdk/windows-x64/windows-embed.json',
                 'platforms/windows/module.json','platforms/windows/SKILL.md',
                 'tools/android/PlayerCodeFeed.java','tools/android/PlayerPresentation.java','tools/android/PresentationFeed.java',
                 'tools/ios/PresentationFeed.swift','tools/ios/WangPresentation.swift','tools/ios/PresentationRuntime.wang',
                 'web/presentation.mjs','web/presentation-render.mjs','web/presentation-wasm.mjs',
                 'sdk/web/web-embed.json','sdk/web/wang_embed.wasm','sdk/web/wang_wasm.wasm') {
            $expected=if ($sdkFile -match '^(tools/windows|platforms/windows)/') {$windowsFull}
                elseif ($sdkFile.StartsWith('sdk/')) {$false} else {$true}
            if (($sdkFile -cin $variant.files) -ne $expected) {throw "Wrong target or profile for $sdkFile"}
            if($sdkFile.StartsWith('sdk/') -and $sdkFile -cin $variant.inputs){throw "SDK output in source inputs: $sdkFile"}
        }
    }
    foreach ($variant in $full,$slim) {
        if ($variant.apps.'gltf-inspect' -cne 'src/tools/GltfInspect.wang' -or
            @($variant.files -ceq "bootstrap/$target/bin/GltfInspect$ext").Count -ne 1 -or
            @($variant.files -ceq 'src/tools/GltfInspect.wang').Count -ne 1 -or
            'templates/PROJECT-DESKTOP-AGENTS.md' -cnotin $variant.files) {
            throw "Missing offline project inspection in $target $($variant.profile)"
        }
    }
    $agent="bootstrap/$target/bin/AgentCli$ext"
    foreach ($variant in $full,$slim) {
        foreach ($toolName in 'ModulePack','PackageInspect') {
            $file="bootstrap/$target/bin/$toolName$ext"
            if (@($variant.files -ceq $file).Count -ne 1) {
                throw "Missing Full-only native application $file"
            }
        }
        foreach ($module in 'src/tools/ModuleInventory.wang','src/tools/ModulePolicy.wang','src/tools/ModulePack.wang') {
            if (@($variant.files -ceq $module).Count -ne 1){throw "Missing module source $module"}
        }
        if ('agent' -cnotin $variant.apps.PSObject.Properties.Name -or $variant.apps.agent -cne 'src/AgentCli.wang' -or
            @($variant.files -ceq $agent).Count -ne 1 -or 'src/AgentCli.wang' -cin $variant.files) {
            throw "Full needs the prebuilt agent for $target"
        }
    }
    if ($slim.withModel -or $slim.withDownloader -or $slim.files -match "/(WangFetch|Model|MmdInspect)(\.exe)?$"){ throw "Cannot omit optional tools for $target" }
    if (($plan.files -join '|') -cne ($full.files -join '|')) {throw 'Default profile is not Full'}
}
Assert-Rejected { & $tool -Target 'windows-x64/../bad' } 'Unsupported desktop target'
Assert-Rejected { & $tool -Target 'macos-x64' } 'Unsupported desktop target'
# Fail before looking up any file when the inventory points at a different application.
& {
    . "$root/scripts/desktop-distribution.ps1"
    $bad=@{apps=@{agent=@{file=(Get-BeAppFile 'editor');bytes=1L;sha256=('0'*64)}}}
    Assert-Rejected { Read-BeRuntimeApp $root $bad 'agent' } 'Invalid bootstrap application record: agent'
    Assert-Rejected { Get-BeAppFile '../agent' } 'Unknown desktop application'
    if ($null -ne (Read-BeRuntimeApp $root @{apps=@{}} 'agent')) {throw 'Missing agent must not resolve to another application'}
}
$optional=& $tool -WithDownloader -WithModel -Target windows-x64 | ConvertFrom-Json
Assert-WangNotice $optional
foreach ($leaf in 'WangFetch.exe','Model.exe','MmdInspect.exe') {
    if ("bootstrap/windows-x64/bin/$leaf" -cnotin $optional.files) { throw "Missing optional application $leaf" }
}
$report=[ordered]@{ok=$true;plans=10;staged=$false;installed=$false}
if ($Stage) {
    . "$root/scripts/guard.ps1"
    $lease=New-BeRunCache
    $previousRuntime=$env:BLACKENGINE_RUNTIME_ROOT
    $env:BLACKENGINE_RUNTIME_ROOT="$($lease.FullName)/private-cache"
    try {
        $out="$($lease.FullName)/new engine"
        $stageResult=& $tool -Action Stage -Out $out -WangExe $WangExe | ConvertFrom-Json
        $verified=& $tool -Action Verify -Out $out | ConvertFrom-Json
        if (!$verified.ok -or $verified.sha256 -cne $stageResult.sha256) {throw 'Stage readback mismatch'}
        Assert-Rejected { & $tool -Action Stage -Out $out } 'Destination already exists'
        $notice="$out/licenses/Wang-MIT.txt"
        $digest=(Get-FileHash -LiteralPath $notice).Hash
        if ($digest -cne (Get-FileHash -LiteralPath "$root/../wang/LICENSE").Hash) {throw 'Wang licence changed in stage'}
        # Keep the length identical. Even a matching rewritten inventory must
        # not authorize modified licence text. Mutate only the temporary copy.
        $inventory="$out/distribution.json"
        $original=[IO.File]::ReadAllText($inventory)
        $bytes=[IO.File]::ReadAllBytes($notice)
        try {
            $changed=$bytes.Clone()
            $changed[0]=[byte][char]'X'
            [IO.File]::WriteAllBytes($notice,$changed)
            $replacement=(Get-FileHash -LiteralPath $notice).Hash.ToLowerInvariant()
            [IO.File]::WriteAllText($inventory,$original.Replace($digest.ToLowerInvariant(),$replacement))
            Assert-Rejected { & $tool -Action Verify -Out $out } 'Missing or unreviewed Wang MIT licence'
        } finally {
            [IO.File]::WriteAllBytes($notice,$bytes)
            [IO.File]::WriteAllText($inventory,$original)
        }
        $be=Join-Path $out (Get-BeExecutableName be)
        $cold=& $be demo list | ConvertFrom-Json
        if ($cold.available -contains $true) {throw 'Expected an empty demo cache'}
        $null=& $be demo require demo2d
        if(!$LASTEXITCODE){throw "Expected empty demo cache refusal"}
        . "$PSScriptRoot/tests/DemoFixture.ps1"
        foreach ($demo in 'demo2d','demo3d') {
            Copy-BeDemoFixture $root $out $demo
            $project="$($lease.FullName)/$demo"
            $null=& $be template init $demo $project
            if ([IO.Directory]::Exists("$project/tests") -or ![IO.File]::Exists("$project/src/gameplay.wang")) {throw 'Bad installed template'}
            $null=& $be editor inspect $project game
            $cache=& $be demo require $demo | ConvertFrom-Json
            $reuse=& $be demo fetch $demo http https://invalid.invalid/mirror | ConvertFrom-Json
            if (!$reuse.cacheHit -or $reuse.root -cne $cache.root) {throw 'Expected offline demo reuse'}
            [IO.File]::AppendAllText("$($cache.root)/templates/sources/$demo/src/main.wang",' ')
            $bad=& $be demo require $demo |ConvertFrom-Json
            if(!$LASTEXITCODE -or $bad.error -notlike "Invalid cached demo file*"){throw "Modified demo must fail verification"}
        }
        [IO.File]::WriteAllText("$out/leak.test.wang",'test')
        Assert-Rejected { & $tool -Action Verify -Out $out } 'Unexpected desktop'
        [IO.File]::Delete("$out/leak.test.wang")
        [IO.File]::AppendAllText("$out/templates/demos.lock.json",' ')
        Assert-Rejected { & $tool -Action Verify -Out $out } 'Desktop file mismatch'
        $report.staged=$true
        $report.verified=$verified
    } finally { $env:BLACKENGINE_RUNTIME_ROOT=$previousRuntime; Close-BeRunCache $lease }
}
$report | ConvertTo-Json -Depth 5 -Compress
