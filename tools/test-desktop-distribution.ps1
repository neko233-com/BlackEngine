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
        $plan.files -cnotcontains "bootstrap/$target/bin/Pet$ext" -or $plan.files -cnotcontains "bootstrap/$target/blackengine-wang-$target$ext" -or
        $plan.files -cnotcontains 'Projects/Demo3D/assets/main.scene' -or $plan.files -cnotcontains 'tools/bootstrap.ps1' -or
        @($plan.files | Where-Object {$_ -cnotin $extensionTemplates}) -match '(^|/)(tests?|build|dist|examples)/|\.test\.wang|\.(pmx|pmd|fbx)$' -or $plan.install) {
        throw "Bad Core plan for $target"
    }
    if ($plan.withModel -or $plan.withDownloader -or 'tools/asset-guid.ps1' -cnotin $plan.files -or 'tools/asset-guid-map.ps1' -cnotin $plan.files) { throw "Core tool mismatch for $target" }
    $full=& $tool -Target $target -Profile Full | ConvertFrom-Json
    foreach($file in 'tools/live2d-package.ps1','tools/live2d-asset.ps1','src/tools/Live2DInspect.wang',
        'src/tools/Live2DBake.wang','tools/live2d/mobile.ps1','tools/live2d/Live2DView.java',
        'tools/live2d/AndroidBridge.inc','tools/live2d/Live2DView.swift','tools/live2d/AppleBridge.inc',
        'tools/live2d/Live2DDraw.c','tools/live2d/Live2DDraw.h',
        'packages/BlackEngine-Live2D/wang.toml','packages/BlackEngine-Live2D/src/Live2D.wang',
        'packages/BlackEngine-Live2D/src/Document.wang','web/live2d.mjs','tools/live2d-native.ps1','tools/live2d-runtime.ps1',
        'editor/src/Live2DHost.wang','src/graphics/Live2DGL.wang','packages/BlackEngine-Live2D/src/Native.wang'){
        if($file -cnotin $full.files -or $file -cin $plan.files){throw "Unexpected Live2D package selection $file for $target"}
    }
    foreach ($file in 'tools/art-batch.ps1','tools/asset-library.ps1','packages/asset-library/src/ArtImport.wang',
        'packages/asset-library/src/UnrealPackage.wang','packages/asset-library/src/Gzip.wang','packages/wang-obj/src/lib.wang'){
        if($file -cnotin $full.files){throw "Missing art importer $file for $target"}
    }
    if (!$full.withModel -or !$full.withDownloader -or 'tools/model-preview.ps1' -cnotin $full.files -or 'tools/plugin.ps1' -cnotin $full.files) { throw "Incomplete Full tools for $target" }
    $slim=& $tool -Target $target -Profile Full -WithModel:$false -WithDownloader:$false | ConvertFrom-Json
    foreach ($variant in $plan,$full,$slim) {
        Assert-WangNotice $variant
        if($target -ceq 'macos-arm64'){
            foreach($name in 'tools/player.ps1','tools/live2d/Scene.metal','tools/live2d/SceneVk.inc','tools/live2d/FrameBlend.inc','tools/ios/build-sim.ps1',
                    'tools/android/shaders/live2d.vert','tools/platform-runtime.ps1','tools/live2d/scene.ps1'){
                if(($name -cin $variant.files) -ne ($variant.profile -ceq 'Full')){throw "Incorrect Mac mobile input $name"}
            }
            if($variant.profile -ceq 'Full' -and @($variant.files -cmatch '^sdk/mobile/.+\.zip$').Count -ne 2){throw 'Mac mobile SDKs missing'}
        }
        foreach ($module in 'build-config','build-helpers','build-nodes','cdn-upload','cdn-local','cdn-rclone','cdn-ssh','cdn-aliyun-cache') {
            if ("editor/tools/$module.ps1" -cnotin $variant.inputs) {throw "Missing Editor build module $module"}
        }
        if('editor/tools/resolve-compiler.ps1' -cnotin $variant.inputs -or 'editor/wang-release.json' -cnotin $variant.inputs){
            throw "Missing Editor or SDK release metadata in $target $($variant.profile)"
        }
        $windowsFull=$target -ceq 'windows-x64' -and $variant.profile -ceq 'Full'
        foreach ($sdkFile in 'sdk/windows-x64/wang_embed.lib','sdk/windows-x64/windows-embed.json',
                 'tools/windows/embed-sdk.ps1','platforms/windows/module.json','platforms/windows/SKILL.md',
                 'tools/android/PlayerCodeFeed.java','tools/android/PlayerPresentation.java','tools/android/PresentationFeed.java',
                 'tools/ios/PresentationFeed.swift','tools/ios/WangPresentation.swift','tools/ios/PresentationRuntime.wang',
                 'tools/ios/build-presentation.ps1','tools/ios/presentation-post.ps1','tools/build-presentation.ps1',
                 'web/build-presentation.ps1','web/embed-sdk.ps1','web/presentation.mjs','web/presentation-render.mjs','web/presentation-wasm.mjs',
                 'sdk/web/web-embed.json','sdk/web/wang_embed.wasm','sdk/web/wang_wasm.wasm') {
            $macMobile=$target -ceq 'macos-arm64' -and $variant.profile -ceq 'Full'
            $expected=$windowsFull -or ($macMobile -and $sdkFile -cmatch '^tools/(android/|ios/|build-presentation\.ps1$)')
            if (($sdkFile -cin $variant.files) -ne $expected) {throw "Wrong target or profile for $sdkFile"}
            if($sdkFile.StartsWith('sdk/') -and $sdkFile -cin $variant.inputs){throw "SDK output in source inputs: $sdkFile"}
        }
    }
    foreach ($variant in $plan,$full,$slim) {
        if ($variant.apps.'gltf-inspect' -cne 'src/tools/GltfInspect.wang' -or
            @($variant.files -ceq "bootstrap/$target/bin/GltfInspect$ext").Count -ne 1 -or
            @($variant.files -ceq 'tools/gltf-asset.ps1').Count -ne 1 -or
            'templates/PROJECT-DESKTOP-AGENTS.md' -cnotin $variant.files) {
            throw "Missing offline project inspection in $target $($variant.profile)"
        }
    }
    $agent="bootstrap/$target/bin/AgentCli$ext"
    if ('agent' -cin $plan.apps.PSObject.Properties.Name -or $agent -cin $plan.files) {throw "Unexpected Core agent for $target"}
    foreach ($variant in $full,$slim) {
        foreach ($toolName in 'ModulePack','PackageInspect') {
            $file="bootstrap/$target/bin/$toolName$ext"
            if (@($variant.files -ceq $file).Count -ne 1 -or $file -cin $plan.files) {
                throw "Missing Full-only native application $file"
            }
        }
        foreach ($script in 'build-wanglib','package-graph','stage-game','stage-framework','stage-damage-prefab') {
            if (@($variant.files -ceq "tools/$script.ps1").Count -ne 1) {throw "Missing Full module tool $script"}
        }
        if ('agent' -cnotin $variant.apps.PSObject.Properties.Name -or $variant.apps.agent -cne 'src/AgentCli.wang' -or
            @($variant.files -ceq $agent).Count -ne 1 -or 'src/AgentCli.wang' -cin $variant.files) {
            throw "Full needs the prebuilt agent for $target"
        }
    }
    if ($slim.withModel -or $slim.withDownloader -or 'tools/plugin.ps1' -cin $slim.files -or 'tools/model-preview.ps1' -cin $slim.files) { throw "Cannot omit optional tools for $target" }
    foreach ($file in @($plan.files)+@("bootstrap/$target/bin/Reef$ext","bootstrap/$target/bin/Dungeon$ext")) {
        if ($file -cnotin $full.files) {throw "Missing Full file $file"}
    }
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
        foreach ($demo in 'demo2d','demo3d') {
            $project="$($lease.FullName)/$demo"
            $null=& "$out/tools/templates.ps1" -Action Create -Project $project -Id $demo -ScenePreset gameplay
            if ([IO.Directory]::Exists("$project/tests") -or ![IO.File]::Exists("$project/src/gameplay.wang")) {throw 'Bad installed template'}
            $null=& "$out/tools/templates.ps1" -Action Info -Project $project
        }
        [IO.File]::WriteAllText("$out/leak.test.wang",'test')
        Assert-Rejected { & $tool -Action Verify -Out $out } 'Unexpected desktop'
        [IO.File]::Delete("$out/leak.test.wang")
        [IO.File]::AppendAllText("$out/Projects/Demo3D/game.settings.json",' ')
        Assert-Rejected { & $tool -Action Verify -Out $out } 'Desktop file mismatch'
        $report.staged=$true
        $report.verified=$verified
    } finally { Close-BeRunCache $lease }
}
$report | ConvertTo-Json -Depth 5 -Compress
