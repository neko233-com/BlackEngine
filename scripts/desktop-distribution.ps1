#requires -Version 7.7
. "$PSScriptRoot/../tools/resolve-gui.ps1"
. "$PSScriptRoot/../tools/bootstrap/runtime.ps1"
. "$PSScriptRoot/../tools/bootstrap/apps.ps1"

. "$PSScriptRoot/../templates/render-presets.ps1"
function Get-BeDesktopSeedFiles {
    'src/WorldRender.wang'
    foreach ($module in (Get-BeRenderPreset 3d).modules) { "src/be/$module.wang" }
    'blackengine.project.json','game.settings.json','player.settings.json','wang.toml',
    'assets/devices.json','assets/game.graph.json','assets/icon.svg','assets/main.scene','assets/night.scene.json',
    'assets/player.audio.json','assets/player.texture.json','assets/preview.png','assets/stone.texture.json',
    'assets/warm.layers.json','assets/models/lunar.glb','assets/models/orbit.glb',
    'src/Anime3d.wang','src/Bits.wang','src/Demo3d.wang','src/Frame.wang','src/gameplay.wang','src/ImageIo.wang',
    'src/main.wang','src/Png.wang','src/ShotCheck.wang','src/Wmath.wang','AGENTS.md'
}

function Copy-BeDesktopFile([string]$From,[string]$To) {
    Assert-BeRuntimePath $From
    Assert-BeRuntimePath $To
    $item=Get-Item -LiteralPath $From -Force
    if ($item.PSIsContainer -or (!$IsWindows -and $item.UnixStat.ItemType -ne 'File')) {throw "Unexpected desktop source: $From"}
    $null=[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($To))
    [IO.File]::Copy($From,$To,$false)
}

function Copy-BeDesktopSeed([string]$Root,[string]$Dest,[string]$Work) {
    $project="$Work/Demo3D"
    $null=& "$Root/tools/templates.ps1" -Action Create -Project $project -Id demo3d -ScenePreset gameplay
    foreach ($name in Get-BeDesktopSeedFiles) {
        $seedFile=if ($name -ceq 'AGENTS.md') {"$Root/templates/PROJECT-DESKTOP-AGENTS.md"} else {"$project/$name"}
        Copy-BeDesktopFile $seedFile "$Dest/Projects/Demo3D/$name"
    }
}


function Get-BeAgentSkillsInputs([string]$Root) {
    # Built-in snapshot of the core pack of the BlackEngine-agent-skills module plus the
    # vendored Wang CLI core used when the sibling module checkout is not installed.
    foreach ($dir in 'skills/agent-skills','tools/agent-skills-cli/src') {
        $base = Join-Path $Root $dir
        Assert-BeRuntimePath $base
        $files = @(Get-ChildItem -LiteralPath $base -File -Recurse -Force | Sort-Object { $_.FullName.Substring($base.Length).Replace('\','/') })
        if ($files.Count -eq 0) { throw "Missing agent-skills input content: $dir" }
        foreach ($file in $files) {
            [IO.Path]::GetRelativePath($Root, $file.FullName).Replace('\','/')
        }
    }
}

function Get-BeDesktopInputs([string]$Root) {
    'editor/tools/cdn-upload.ps1','editor/tools/cdn-rclone.ps1','editor/tools/cdn-ssh.ps1','editor/tools/cdn-aliyun-cache.ps1',
    'editor/tools/cdn-local.ps1','editor/tools/build-config.ps1','editor/tools/build-helpers.ps1','editor/tools/build-nodes.ps1',
    'editor/examples/cdn/cdn.json','editor/examples/cdn/machine.json','editor/examples/BuildConfigs/mini.json','editor/examples/BuildConfigs/offline.json','editor/examples/BuildConfigs/release.json',
    'wang.toml','editor/wang.toml','editor/wang.lock','editor/tools/resolve-compiler.ps1','assets/branding/default/app.ico','assets/branding/app.svg',
    'scripts/guard.ps1','scripts/build-cache.ps1','scripts/platform.ps1','scripts/editor.ps1',
    'tools/wang.ps1','tools/be.ps1','tools/resolve-gui.ps1','tools/desktop-runtime.ps1','tools/bootstrap.ps1',
    'tools/bootstrap/runtime.ps1','tools/bootstrap/apps.ps1','tools/bootstrap/overlay.ps1',
    'tools/templates.ps1','tools/player-identity.ps1','tools/read-game-settings.ps1','tools/player-boundary.ps1','tools/project-graph.ps1',
    'tools/read-graph.ps1','tools/read-scene.ps1','tools/asset-audit.ps1','tools/gltf-tool.ps1',
    'tools/asset-guid.ps1','tools/asset-guid-map.ps1','tools/gltf-asset.ps1','tools/editor-extension.ps1',
    'tools/build-target.ps1','templates/BuildTarget.wang.in','src/tools/TargetBuildConfig.wang','src/tools/ModulePolicy.wang',
    'src/tools/ModuleStrip.wang','src/tools/Asmdef.wang','docs/build-targets.md','platforms/harmonyos/module.json','platforms/harmonyos/SKILL.md',
    'editor/examples/hot-extensions/Extensions.wang','editor/examples/hot-extensions/EditorApi.wang',
    'tools/ensure-vbuilder.ps1','tools/default-skills.ps1','tools/agent-skills.json','tools/ensure-agent-skills.ps1',
    'tools/simple-cloud-server.ps1','docs/simple-cloud-server.md',
    'packages/BlackEngine-SimpleCloudServer/wang.toml','packages/BlackEngine-SimpleCloudServer/src/Lib.wang',
    'packages/BlackEngine-SimpleCloudServer/src/Http.wang','packages/BlackEngine-SimpleCloudServer/src/Tcp.wang',
    'packages/BlackEngine-SimpleCloudServer/src/Wire.wang','packages/BlackEngine-SimpleCloudServer/schema/game_server.proto',
    'packages/BlackEngine-SimpleCloudServer/vendor/bytemsg233/GameProtocol.wang',
    'packages/BlackEngine-SimpleCloudServer/vendor/wang-protobuf/src/lib.wang',
    'packages/BlackEngine-SimpleCloudServer/vendor/wang-protobuf/LICENSE',
    'packages/BlackEngine-SimpleCloudServer/vendor/wang-bytes/src/lib.wang',
    'packages/BlackEngine-SimpleCloudServer/vendor/wang-bytes/LICENSE',
    'packages/BlackEngine-SimpleCloudServer/tools/ServiceProbe.wang'
    foreach ($f in Get-BeAgentSkillsInputs $Root) { $f }
    'templates/render-presets.ps1','templates/WorldRender.wang.in','templates/SpriteRender.wang.in'
    foreach ($module in (Get-BeRenderPreset hd2d).modules) { "src/$module.wang" }
    'templates/prepare.ps1','templates/prepare-hit.ps1','templates/catalog.json','templates/PROJECT-DESKTOP-AGENTS.md',
    'templates/gameplay.wang.in','templates/sprites.wang.in','templates/sprites.graph.json','templates/devices.json',
    'templates/previews/demo2d.png','templates/previews/demo3d.png','templates/previews/gameplay.png','templates/previews/sprites.png',
    'assets/player.audio.json','assets/player.texture.json','assets/stone.texture.json','assets/warm.layers.json','assets/player.scene.json',
    'assets/sprites.png','assets/sprites-night.png','assets/models/orbit.glb','assets/models/lunar.glb'
    foreach ($preset in 'models','gameplay','behavior') {
        "assets/$preset.scene.json","assets/$preset-night.scene.json","assets/$preset.graph.json"
    }
    foreach ($id in 'demo2d','demo3d') {
        $file="templates/sources/$id.sha256"
        $file
        Assert-BeRuntimePath "$Root/$file"
        foreach ($line in [IO.File]::ReadAllLines("$Root/$file")) {
            if ($line -cmatch '^[A-F0-9]{64}  tests/[\w-]+\.test\.wang$') { continue }
            if ($line -cnotmatch '^[A-F0-9]{64}  ((?:src/[\w-]+\.wang|docs/[\w-]+\.md|README\.md|wang\.toml))$') {throw 'Unexpected template source'}
            "templates/sources/$id/$($Matches[1])"
        }
    }
}

function Get-BeAiAuthoringInputs([string]$Root) {
    # Built-in AI-group authoring tools + editor-only assets + CSV plugin tags.
    # Runtime player packages never copy editor/*-assets; only the Editor gets them.
    $paths = [Collections.Generic.List[string]]::new()
    $exact = @(
        'src/editor/VfxNaming.wang','src/editor/VfxTextures.wang','src/editor/VfxStudio.wang',
        'src/editor/AuthoringWindow.wang','src/editor/ProjectStudio.wang',
        'src/editor/PixelStudio.wang','src/editor/AudioStudio.wang',
        'src/editor/AtlasStudio.wang','src/editor/TerrainStudio.wang',
        'src/tools/VfxStudioTool.wang','src/tools/PixelStudioTool.wang',
        'src/tools/AudioStudioTool.wang','src/tools/AtlasStudioTool.wang','src/tools/TerrainStudioTool.wang',
        'tools/vfx-studio.ps1','tools/pixel-studio.ps1','tools/audio-studio.ps1',
        'tools/atlas-studio.ps1','tools/terrain-studio.ps1',
        'tools/github-mirror.ps1','tools/plugin-tags.ps1','tools/plugin-tags.csv',
        'tools/dcc-blender.ps1','tools/mcp-adapters.ps1',
        'docs/vfx-studio.md','docs/pixel-studio.md','docs/audio-studio.md',
        'docs/atlas-studio.md','docs/terrain-studio.md',
        'docs/github-mirror.md','docs/plugin-tags.md','docs/dcc-mcp-adapters.md'
    )
    foreach ($name in $exact) {
        if ([IO.File]::Exists("$Root/$name")) { $paths.Add($name) }
    }
    foreach ($folder in Get-ChildItem -LiteralPath "$Root/editor" -Directory -Filter '*-assets' -ErrorAction SilentlyContinue) {
        foreach ($file in Get-ChildItem -LiteralPath $folder.FullName -Recurse -File) {
            $rel = [IO.Path]::GetRelativePath($Root, $file.FullName).Replace('\', '/')
            if ($rel -notmatch '(^|/)(\.{1,2}|\.git|tests?)/' -and $rel -notmatch '\.test\.wang$') { $paths.Add($rel) }
        }
    }
    foreach ($pkg in @('BlackEngine-DCC-Blender','BlackEngine-MCP-Tripo','BlackEngine-MCP-Suno')) {
        $dir = "$Root/packages/$pkg"
        if ([IO.Directory]::Exists($dir)) {
            foreach ($file in Get-ChildItem -LiteralPath $dir -Recurse -File) {
                $rel = [IO.Path]::GetRelativePath($Root, $file.FullName).Replace('\', '/')
                if ($rel -notmatch '(^|/)(\.{1,2}|\.git|tests?)/' -and $rel -notmatch '\.test\.wang$') { $paths.Add($rel) }
            }
        }
    }
    foreach ($scope in @('packages','src','tools')) {
        foreach ($file in Get-ChildItem -LiteralPath "$Root/$scope" -Recurse -File -Filter 'tags.csv' -ErrorAction SilentlyContinue) {
            $rel = [IO.Path]::GetRelativePath($Root, $file.FullName).Replace('\', '/')
            if ($rel -notmatch '(^|/)(\.{1,2}|\.git|tests?)/') { $paths.Add($rel) }
        }
    }
    $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($name in $paths) { [void]$seen.Add($name) }
    return @($seen)
}

function Get-BeDesktopPlan {
    param([string]$Target,[ValidateSet('Core','Full')][string]$Profile='Core',[switch]$WithModel=($Profile -eq 'Full'),[switch]$WithDownloader=($Profile -eq 'Full'))
    $root=Split-Path $PSScriptRoot
    if (!$Target) { $Target=Get-BeBootstrapTarget }
    if ($Target -cnotmatch '\A(?:windows-x64|macos-arm64|linux-(?:x64|arm64))\z') {throw "Unsupported desktop target: $Target"}
    $ext=if ($Target.StartsWith('windows-')) {'.exe'} else {''}
    $pin=Read-BeGuiPin ([IO.File]::ReadAllText("$root/editor/wang.toml")) ([IO.File]::ReadAllText("$root/editor/wang.lock"))
    $release=[regex]::Match([IO.File]::ReadAllText("$root/wang.toml"),'(?m)^version\s*=\s*"([^"]+)"\s*$').Groups[1].Value
    $bundle="bootstrap/$Target"
    $apps=[ordered]@{editor='editor/src/main.wang';probe='editor/tests/DesktopRuntimeProbe.wang';pet='packages/DesktopPetFramework/demo/main.wang'}
    # Static GLB is a built-in project format, independent of the optional MMD viewer.
    $apps['gltf-inspect']='src/tools/GltfInspect.wang'
    $inputs=@(Get-BeDesktopInputs $root) + @(Get-BeAiAuthoringInputs $root) + @('editor/wang-release.json')
    if ($Profile -eq 'Full') {
        $inputs+=@('tools/live2d-package.ps1','tools/live2d-native.ps1','tools/live2d-runtime.ps1',
            'packages/BlackEngine-Live2D/wang.toml','packages/BlackEngine-Live2D/README.md',
            'packages/BlackEngine-Live2D/src/Native.wang','src/graphics/Live2DGL.wang','editor/src/Live2DHost.wang','web/live2d.mjs')
        if ($Target -cne 'windows-x64') {
            $inputs+=@('packages/BlackEngine-Live2D/src/Live2D.wang','packages/BlackEngine-Live2D/src/Document.wang',
                'src/tools/Live2DInspect.wang','tools/live2d-asset.ps1')
        }
        $inputs+=@('src/tools/Live2DBake.wang','tools/live2d/mobile.ps1','tools/live2d/Live2DView.java',
            'tools/live2d/AndroidBridge.inc','tools/live2d/Live2DView.swift','tools/live2d/AppleBridge.inc',
            'tools/live2d/Live2DDraw.c','tools/live2d/Live2DDraw.h')
        $inputs+=@('tools/art-batch.ps1','tools/art-catalog.ps1','tools/art-instance.ps1','tools/art-scenes.ps1',
            'tools/art-unreal.ps1','tools/art-mesh.ps1','tools/art-skin.ps1','docs/portable-art.md','docs/asset-library.md',
            'packages/asset-library/src/ArtImport.wang','packages/asset-library/src/PortableAsset.wang',
            'packages/asset-library/src/UnrealPackage.wang','packages/asset-library/src/UnityArchive.wang',
            'packages/wang-obj/src/lib.wang')
        if ($Target -cne 'windows-x64') {
            $inputs+=@('tools/asset-library.ps1','packages/asset-library/wang.toml','packages/asset-library/src/Library.wang')
        }
        $inputs+=@('packages/video/wang.toml','packages/video/README.md','packages/video/src/Video.wang',
            'packages/video/src/ApplePlayer.wang','src/platform/Cursor.wang','docs/agent-cli.md',
            'tools/diagram.ps1','src/tools/DiagramCli.wang','src/editor/DiagramDesign.wang',
            'tools/build-profile.ps1','src/tools/BuildProfiles.wang')
        if ($Target -cne 'windows-x64') {
            $inputs+=@('src/core/PngDecode.wang',
                'src/core/PngPalette.wang','src/core/WebP.wang','src/core/Gif.wang','src/core/RasterDecode.wang',
                'src/graphics/DesktopGL.wang','packages/asset-library/src/Tga.wang','packages/asset-library/src/Gzip.wang',
                'web/media.mjs','tools/stage-media.ps1')
        }
        $apps.agent='src/AgentCli.wang'
        $apps['package-inspect']='src/tools/PackageInspect.wang'
        $apps['module-pack']='src/tools/ModulePack.wang'
        $apps['cinematic']='src/tools/CinematicTimelineCli.wang'
        $inputs+=@('tools/cinematic.ps1','tools/project-git.ps1','tools/project-git-excel.ps1','docs/cinematic.md')
        foreach ($lesson in 'atrium-reveal','checkpoint-dialogue','signal-pursuit') {
            foreach ($leaf in 'main.cinematic.json','main.film-scene.json','README.md') {
                $inputs+="examples/cinematic-lessons/$lesson/$leaf"
            }
        }
        $inputs+='examples/cinematic-lessons/signal-pursuit/main.director.json'
        $inputs+=@('tools/build-wanglib.ps1','tools/package-graph.ps1','tools/stage-game.ps1',
            'tools/stage-damage-prefab.ps1','tools/stage-framework.ps1','tools/platform-modules.ps1')
        foreach ($platform in 'android','ios','web') {
            $inputs+=@("platforms/$platform/module.json","platforms/$platform/SKILL.md")
        }
        $apps.reef='examples/TidalGarden/src/main.wang'
        $apps.dungeon='packages/BlackEngine-Dungeon2D/demo/main.wang'
    }
    if ($WithModel) {
        $apps.model='examples/ModelStudio/src/main.wang'
        $apps['mmd-inspect']='src/tools/MmdInspect.wang'
        $inputs+='tools/model-preview.ps1'
    }
    # Windows Full already includes the capture reader in its authoring tools.
    if ($Target -cne 'windows-x64' -or $Profile -cne 'Full') {
        $inputs+=@('tools/hot-server.mjs','tools/hot-server.ps1','tools/assetbundle.mjs','web/assetbundle.mjs')
    }
    if ($Target -cne 'windows-x64' -or $Profile -cne 'Full') { $inputs+='scripts/bmp.ps1' }
    if ($WithDownloader) { $apps.fetch='../wang/tools/wang-fetch/src/main.wang';$inputs+='tools/plugin.ps1' }
    $fonts=@('NotoSansSC-Regular.ttf','NotoSerifSC-Regular.ttf','OFL-NotoSansSC.txt','OFL-NotoSerifSC.txt')
    $files=@('distribution.json','licenses/Wang-MIT.txt',"$bundle/runtime.json","$bundle/blackengine-wang-$Target$ext","$bundle/$(Get-BeRuntimeAsset gui $Target $pin)")
    foreach ($name in $apps.Keys) {
        $file=[IO.Path]::GetFileNameWithoutExtension((Get-BeAppFile $name))
        $files+="$bundle/bin/$file$ext"
    }
    foreach ($font in $fonts) { $files+="$bundle/bin/fonts/$font" }
    foreach ($name in Get-BeDesktopSeedFiles) { $files+="Projects/Demo3D/$name" }
    if ($Target -ceq 'windows-x64' -and $Profile -eq 'Full') {
        $inputs+=@(Get-BeWindowsToolInputs)
        $inputs+='platforms/windows/module.json','platforms/windows/SKILL.md'
        $files+='sdk/windows-x64/wang_embed.lib','sdk/windows-x64/windows-embed.json'
        $files+='sdk/web/web-embed.json','sdk/web/wang_embed.wasm','sdk/web/wang_wasm.wasm'
        $files+=@('blackengine.exe','blackengine-studio.exe','BlackEngine-Editor.exe','studio.ps1','pm/blackengine-PM.exe','pm/pm.html')
        if ([IO.File]::Exists("$root/src/game/RunMario.wang")) { $files+='blackengine-mario.exe' }
        foreach ($font in $fonts) { $files+="fonts/$font" }
    }
    if ($Profile -eq 'Full') {
        foreach($file in 'tools/spine.ps1','src/tools/SpineInspect.wang','src/lib/spine/Atlas.wang',
            'tools/spine-runtime.ps1','src/lib/spine/MacCore.wang','src/lib/spine/CoreAdapter.wang','src/lib/spine/Official.wang','docs/Spine.md',
            'src/lib/spine/LICENSE-Spine-Runtimes.txt',
            'src/lib/spine/Data.wang','src/lib/spine/Export.wang','src/lib/spine/Pose.wang',
            'src/lib/spine/Runtime.wang','src/lib/spine/Skel.wang'){
            if($file -notin $inputs){$inputs+=$file}
        }
        if($Target -ceq 'macos-arm64'){
            foreach($file in 'editor/src/SpineHost.wang','src/graphics/SpineGL.wang','editor/src/PresenterArena.wang',
                'src/game/SpinePresenter.wang','src/graphics/ArcadeGL.wang','src/game/Arcade2D.wang','src/lib/Spine43.wang',
                'editor/src/Pointer.wang','tools/presenter.ps1','packages/BlackEngine-LipSync/src/LipSync.wang'){
                if($file -notin $inputs){$inputs+=$file}
            }
        }
        foreach($file in 'tools/platform-setup.ps1','tools/player-build.ps1','tools/player-host.ps1','tools/platform-runtime.ps1','platforms/runtime.lock.json',
            'tools/live2d/scene.ps1','tools/live2d/Scene.wang.in','tools/live2d/SceneVk.inc','tools/live2d/FrameBlend.inc','tools/live2d/Scene.metal',
            'tools/android/shaders/live2d.vert','tools/android/shaders/live2d.frag','src/core/Component.wang','src/core/GameObject.wang'){
            if($file -notin $inputs){$inputs+=$file}
        }
        if($Target -ceq 'macos-arm64'){
            . "$PSScriptRoot/mac-mobile.ps1"
            foreach($file in Get-BeMacMobileInputs){if($file -notin $inputs){$inputs+=$file}}
            foreach($file in 'tools/presenter.ps1','editor/src/PresenterArena.wang','editor/src/Pointer.wang',
                    'src/game/Arcade2D.wang','src/game/SpinePresenter.wang','src/graphics/ArcadeGL.wang','src/lib/Spine43.wang',
                    'src/core/Bmath.wang','src/core/Image.wang','src/core/Png.wang','src/core/Deflate.wang',
                    'packages/BlackEngine-LipSync/src/LipSync.wang'){
                if($file -notin $inputs){$inputs+=$file}
            }
            foreach($module in Get-BeMobileArchives $root){$files+="sdk/mobile/$($module.file)"}
        }
    }
    $files+=$inputs
    $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($name in $files) {
        if ($name -match '(^|/)(\.{1,2}|\.git|tests?|dist|build|)(/|$)|\.test\.wang|[:\\]|[. ](/|$)|\.(pmx|pmd|fbx|vmd|pem|key|p12|pfx|msi)$' -or !$seen.Add($name)) {
            throw "Invalid desktop path: $name"
        }
    }
    [pscustomobject]@{schema='be.desktop-plan/1';release=$release;target=$Target;profile=$Profile;withModel=[bool]$WithModel
        withDownloader=[bool]$WithDownloader;install=$false;launcher="$bundle/bin/Editor$ext";bundle=$bundle;apps=$apps;inputs=$inputs;fonts=$fonts;files=$files}
}

function New-BeDesktopApps($Plan,[string]$Root,[string]$Work,[string]$Wang) {
    # One independent output per application. Match guard.ps1's two slots.
    # Collect by name, then restore plan order for deterministic manifests.
    $entries=$Plan.apps
    $rows=@($entries.Keys | ForEach-Object -ThrottleLimit 2 -Parallel {
        $ErrorActionPreference='Stop'
        $name=$_
        $base=$using:Root
        $inputs=$using:entries
        try {
            . "$base/scripts/guard.ps1"
            . "$base/scripts/desktop-distribution.ps1"
            $app=New-BeDesktopApp $name $inputs[$name] $base $using:Work $using:Wang
            @{name=$name;app=$app}
        } catch { @{name=$name;failure=$_.Exception.Message} }
    })
    $results=@{}
    foreach ($row in $rows) {
        if ($row.ContainsKey('failure')) {throw "Desktop build failed for $($row.name): $($row.failure)"}
        $results.Add($row.name,$row.app)
    }
    $apps=[ordered]@{}
    foreach ($name in $entries.Keys) {
        if (!$results[$name]) {throw "Missing desktop build result for $name"}
        $apps[$name]=$results[$name]
    }
    $apps
}

function New-BeDesktopApp([string]$name,[string]$path,[string]$Root,[string]$Work,[string]$Wang) {
    $opts=@{Wang=$Wang;Root=$Root;OutDir="$Work/bin-$name";Entry="$Root/$path";RequireOwnership=$true
        TimeoutSeconds=420;SlotWaitSeconds=30;ExtraArgs=@('--backend','native','--no-plugins')}
    if ($name -in 'editor','probe') {
        $folder="$Root/editor"
        . "$folder/tools/resolve-compiler.ps1"
        $opts.Wang=Resolve-EditorCompiler $Wang
        $opts.Root=$folder
        $opts.LockedEditor=$true
    } elseif ($name -in 'agent','cinematic','mmd-inspect','gltf-inspect','package-inspect','module-pack') {
        $folder=$Root
    } elseif ($name -eq 'fetch') {
        . "$Root/tools/plugin.ps1"
        return New-BePluginSourceClient $Work $Wang
    } else {
        $folder=Split-Path "$Root/$path"
        if ((Split-Path -Leaf $folder) -ceq 'src') { $folder=Split-Path $folder }
        $opts.LockedGui=$true
    }
    Push-Location -LiteralPath $folder
    try { $built=Invoke-BeBuildBin @opts } finally { Pop-Location }
    $digest=$built.Sha256
    if ($IsWindows) {
        # Only the fresh native output copy, never the build-cache object,
        # third-party compiler or externally supplied downloader.
        . "$Root/tools/windows/long-path.ps1"
        $digest=Set-BeWindowsLongPath -File $built.Exe.FullName -Wang $Wang -Root $Root -Work $Work
    }
    @{path=$built.Exe.FullName;sha256=$digest}
}

# ../wang/LICENSE, Git blob c48c8fd54fdf20d1a7fc203ea587300e6e0301f1.
# Accept the checked-in LF text and its Git for Windows CRLF checkout only.
# Verify the shipped bytes independently of distribution.json and ../wang.
function Assert-BeDesktopWangLicense([string]$File) {
    Assert-BeRuntimePath $File
    $item=Get-Item -LiteralPath $File -Force -ErrorAction SilentlyContinue
    if (!$item -or $item.PSIsContainer -or (!$IsWindows -and $item.UnixStat.ItemType -ne 'File') -or
        $item.Length -notin 1068,1089 -or (Get-BeRuntimeHash $File) -cnotin @(
            '87beca26fe32aab3f58a3bac3aa1c8e44bc2c04d216f7632039297a5a8f6a67c',
            'ffd3ea941cf05c1fdc562e318f4c72e5e0e297f593c29f93b0b943a24e965221'
        )) {throw "Missing or unreviewed Wang MIT licence: $File"}
}

function Copy-BeDesktopWangLicense([string]$Root,[string]$Dest) {
    $source=Join-Path (Split-Path -Parent $Root) 'wang/LICENSE'
    Assert-BeDesktopWangLicense $source
    $notice=Join-Path $Dest 'licenses/Wang-MIT.txt'
    Copy-BeDesktopFile $source $notice
    Assert-BeDesktopWangLicense $notice
}

function Copy-BeDesktopInputs($Plan,[string]$Root,[string]$Dest) {
    Copy-BeDesktopWangLicense $Root $Dest
    foreach ($path in $Plan.inputs) { Copy-BeDesktopFile "$Root/$path" "$Dest/$path" }
    $source="$Dest/tools/templates.ps1"
    $body=[IO.File]::ReadAllText($source)
    $anchor='$desktopTemplates = $false'
    if ($body.Split($anchor,[StringSplitOptions]::None).Length -ne 2) {throw 'Template staging flag not found'}
    [IO.File]::WriteAllText($source,$body.Replace($anchor,'$desktopTemplates = $true'))
    $templates=& $source -Action List | ConvertFrom-Json
    if ($templates.Count -ne 2 -or $templates.available -contains $false) {throw 'Installed template integrity check failed'}
}


function Get-BeWindowsToolInputs {
    # Reviewed authoring dependencies only. No Git walk or project glob.
    $index="$PSScriptRoot/windows-authoring.txt"
    Assert-BeRuntimePath $index
    foreach ($item in [IO.File]::ReadAllLines($index)) {
        if ($item -cnotmatch '\A(?:assets|packages|src|tools|pm/skills|minigame/runtime|web)/(?:[a-zA-Z0-9_-]+/)*[a-zA-Z0-9._-]+\z' -or
            $item -match '\.(zip|exe|dll|so|dylib|glb|obj|pdb|pem|crt)$') {throw "Unexpected Windows authoring file: $item"}
        $item
    }
    'scripts/bmp.ps1','tools/asset-library.ps1','tools/preview-field-guide.ps1',
    'packages/ui-presets/wang.toml','packages/ui-presets/src/Presets.wang','packages/ui-presets/wang.assets.json',
    'packages/ui-presets/assets/minimap.catalog.json','packages/ui-presets/assets/inventory.catalog.json',
    'packages/ui-presets/assets/audio.catalog.json','packages/ui-presets/assets/art/terrain.png',
    'packages/ui-presets/assets/art/items.png','packages/ui-presets/assets/audio/select.wav',
    'packages/shader2d/wang.toml','packages/shader2d/src/Shader2d.wang','packages/shader2d/wang.lock',
    'packages/asset-library/wang.toml','packages/asset-library/src/Library.wang',
    'packages/asset-library/examples/field-guide/wang.toml','packages/asset-library/examples/field-guide/wang.lock',
    'packages/asset-library/examples/field-guide/src/main.wang','packages/asset-library/examples/field-guide/src/Guide.wang'
}

# Only the static library and a portable, content-bound receipt are shipped.
# The ABI check executable is local to the packaging run.
function New-BeWindowsEmbedSdk([string]$Root,[string]$Dest,[string]$Work,[string]$Wang) {
    . "$Root/tools/windows/embed-sdk.ps1"
    $pin=Get-BeWindowsEmbedPin
    $build=& "$Root/tools/windows/build-embed.ps1" -Action Ensure -Pack -PackRoot $Work -WangExe $Wang -SourceCommit $env:BE_WINDOWS_EMBED_COMMIT
    if ($build.abi -ne $pin.abi -or $build.target -cne $pin.target -or
        $build.compilerSha256 -cne (Get-BeRuntimeHash $Wang) -or $build.headerSha256 -cne $pin.headerSha256 -or
        ($env:BE_WINDOWS_EMBED_COMMIT -and $build.commit -cne $env:BE_WINDOWS_EMBED_COMMIT)) {
        throw 'Windows Embed build did not match the reviewed compiler and header'
    }
    $sdk="$Dest/sdk/windows-x64"
    $archive="$sdk/wang_embed.lib"
    Copy-BeDesktopFile $build.library $archive
    if ((Get-BeRuntimeHash $archive) -cne $build.sha256 -or ([IO.FileInfo]$archive).Length -ne $build.bytes) {
        throw 'Staged Windows Embed library changed'
    }
    $publisher=$build.PSObject.Properties['publisherArchives'] -and $build.publisherArchives -eq $true
    $receipt=New-BeWindowsEmbedMetadata $build.commit $build.version $build.compilerSha256 $build.sha256 $build.bytes $build.nativeLibraries -PublisherArchives:$publisher -CompilerVersion $build.compilerVersion
    [IO.File]::WriteAllText("$sdk/windows-embed.json",$receipt)

    . "$Root/tools/windows/msvc.ps1"
    $unit=Join-Path $Work 'embed-check.cpp'
    $exe=Join-Path $Work 'embed-check.exe'
    $check=@'
#include "WangEmbed.h"
static_assert(WANG_EMBED_ABI_VERSION == 2, "ABI header mismatch");
int main() { return wang_embed_abi_version() == WANG_EMBED_ABI_VERSION ? 0 : 1; }
'@
    if($publisher){
        $check=@'
#include "WangEmbed.h"
static_assert(WANG_EMBED_ABI_VERSION == 2, "ABI header mismatch");
int main() {
    auto volatile configure = &wang_embed_enable_signed_updates;
    auto volatile apply = &wang_embed_apply_signed_update;
    auto volatile epoch = &wang_embed_signed_update_epoch;
    return wang_embed_abi_version() == WANG_EMBED_ABI_VERSION && configure && apply && epoch ? 0 : 1;
}
'@
    }
    [IO.File]::WriteAllText($unit,$check)
    $flags=@('/nologo','/MT','/std:c++17',"/I$Dest/tools/ios","/I$vc/include","/I$include/ucrt","/I$include/shared",
        "/I$include/um","/Fo$Work/embed-check.obj","/Fe$exe",$unit,$archive,'/link','/MACHINE:X64',
        "/LIBPATH:$vc/lib/x64","/LIBPATH:$lib/ucrt/x64","/LIBPATH:$lib/um/x64",'user32.lib','gdi32.lib')+$build.nativeLibraries
    $null=Invoke-BeProcess "$vc/bin/Hostx64/x64/cl.exe" $flags 180 -SlotWaitSeconds 30
    $null=Invoke-BeProcess $exe @() 30 -SlotWaitSeconds 30
}

function New-BeWindowsTools($Plan,[string]$Root,[string]$Dest,[string]$Work,[string]$Wang) {
    if (!$IsWindows) { throw 'Native Windows tools require the Windows host' }
    New-BeWindowsEmbedSdk $Root $Dest $Work $Wang
    . "$Root/tools/wang.ps1"
    . "$Root/web/embed-sdk.ps1"
    $webSdk=Get-BeWebSdk $Wang
    foreach($leaf in 'wang_wasm.wasm','wang_embed.wasm','web-embed.json'){
        Copy-BeDesktopFile "$($webSdk.directory)/$leaf" "$Dest/sdk/web/$leaf"
    }
    $null=Read-BeWebSdk "$Dest/sdk/web" $webSdk.compilerSha256 $webSdk.source
    . "$Root/tools/windows/long-path.ps1"
    $entries=[ordered]@{'blackengine.exe'='src/main.wang';'blackengine-studio.exe'='src/editor/Desktop.wang'}
    if ('blackengine-mario.exe' -cin $Plan.files) { $entries['blackengine-mario.exe']='src/game/RunMario.wang' }
    foreach ($name in $entries.Keys) {
        # Studio uses the desktop host APIs, which need the native backend.
        $app=Invoke-BeBuildBin -Wang $Wang -Root $Root -Entry "$Root/$($entries[$name])" -OutDir "$Work/$name-bin" -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 600
        Copy-BeDesktopFile $app.Exe.FullName "$Dest/$name"
        $null=Set-BeWindowsLongPath -File "$Dest/$name" -Wang $Wang -Root $Root -Work $Work -Stage $Dest
    }
    Copy-BeDesktopFile "$Dest/$($Plan.launcher)" "$Dest/BlackEngine-Editor.exe"
    Copy-BeDesktopFile "$Root/scripts/studio.ps1" "$Dest/studio.ps1"
    foreach ($leaf in $Plan.fonts) { Copy-BeDesktopFile "$Dest/$($Plan.bundle)/bin/fonts/$leaf" "$Dest/fonts/$leaf" }
    $null=& "$Root/pm/build.ps1" -OutDir "$Work/pm" -WangExe $Wang
    foreach ($file in 'blackengine-PM.exe','pm.html') { Copy-BeDesktopFile "$Work/pm/$file" "$Dest/pm/$file" }
    $null=Set-BeWindowsLongPath -File "$Dest/pm/blackengine-PM.exe" -Wang $Wang -Root $Root -Work $Work -Stage $Dest
    $version=Invoke-BeProcess "$Dest/blackengine.exe" @('--mode','version') 60
    if ("$version".Trim() -cne "blackengine $($Plan.release)") { throw 'Engine version mismatch' }
}

function Assert-BeDesktopTree($Plan,[string]$Dest) {
    Assert-BeRuntimePath $Dest
    $expected=[Collections.Generic.HashSet[string]]::new([string[]]$Plan.files,[StringComparer]::Ordinal)
    $directories=[Collections.Generic.Stack[string]]::new()
    $directories.Push($Dest)
    while ($directories.Count) {
        foreach ($path in [IO.Directory]::EnumerateFileSystemEntries($directories.Pop())) {
            $relative=[IO.Path]::GetRelativePath($Dest,$path).Replace('\','/')
            $attributes=[IO.File]::GetAttributes($path)
            if ($attributes -band [IO.FileAttributes]::ReparsePoint) {throw "Unexpected desktop link: $relative"}
            if ($attributes -band [IO.FileAttributes]::Directory) {
                if (!$Plan.files.Where({$_.StartsWith($relative+'/',[StringComparison]::Ordinal)},'First').Count) {throw "Unexpected desktop folder: $relative"}
                $directories.Push($path)
            } elseif (!$expected.Remove($relative) -or (!$IsWindows -and (Get-Item -Force -LiteralPath $path).UnixStat.ItemType -ne 'File')) {
                throw "Unexpected desktop file: $relative"
            }
        }
    }
    if ($expected.Count) {throw "Missing desktop files: $($expected -join ', ')"}
}

function Get-BeDesktopManifest($Plan,[string]$Dest) {
    $hashes=[ordered]@{}
    foreach ($path in $Plan.files) {
        if ($path -cne 'distribution.json') { $hashes[$path]=Get-BeRuntimeHash "$Dest/$path" }
    }
    [ordered]@{schema='be.desktop-distribution/1';release=$Plan.release;target=$Plan.target;profile=$Plan.profile
        withModel=$Plan.withModel;withDownloader=$Plan.withDownloader;launcher=$Plan.launcher;files=$hashes} | ConvertTo-Json -Depth 4 -Compress
}

function Test-BeDesktopInstallation($Plan,[string]$Dest) {
    Assert-BeDesktopTree $Plan $Dest
    Assert-BeDesktopWangLicense "$Dest/licenses/Wang-MIT.txt"
    $path="$Dest/distribution.json"
    if (([IO.FileInfo]$path).Length -gt 1MB -or [IO.File]::ReadAllText($path) -cne (Get-BeDesktopManifest $Plan $Dest)) {throw 'Desktop file mismatch'}
    $bundle="$Dest/$($Plan.bundle)"
    $lock=Read-BeRuntimeLock $bundle "$Dest/editor"
    $release=Get-Content -LiteralPath "$Dest/editor/wang-release.json" -Raw | ConvertFrom-Json -AsHashtable
    if($lock.wang.sha256 -cne $release.assets[$Plan.target].compilerSha256){throw 'Packaged compiler differs from the Wang release'}
    if ($lock.release -cne $Plan.release -or $lock.apps.Count -ne $Plan.apps.Count) {throw 'Desktop runtime release mismatch'}
    foreach ($name in $Plan.apps.Keys) {
        if (!(Read-BeRuntimeApp $bundle $lock $name)) {throw "Desktop application missing: $name"}
    }
    foreach ($asset in $lock.wang,$lock.gui) {
        $file="$bundle/$($asset.file)"
        if (([IO.FileInfo]$file).Length -ne $asset.bytes -or (Get-BeRuntimeHash $file) -cne $asset.sha256) {throw "Desktop runtime mismatch: $file"}
    }
    Assert-BeNativeTarget "$bundle/$($lock.wang.file)"
    if ($Plan.target -ceq 'windows-x64' -and $Plan.profile -ceq 'Full') {
        . "$PSScriptRoot/../tools/windows/embed-sdk.ps1"
        $native=Read-BeWindowsEmbedSdk $Dest "$bundle/$($lock.wang.file)" -ExpectedCommit $release.commit -ExpectedVersion $release.version -ExpectedCompilerVersion $release.version -RequirePublisherArchives
        . "$PSScriptRoot/../web/embed-sdk.ps1"
        $null=Read-BeInstalledWebSdk $Dest "$bundle/$($lock.wang.file)" $native.commit
    }
    [ordered]@{ok=$true;target=$Plan.target;profile=$Plan.profile;files=$Plan.files.Count;apps=@($Plan.apps.Keys)
        launcher=$Plan.launcher;sha256=Get-BeRuntimeHash $path;compiler=$lock.wang.sha256;installed=$false}
}
