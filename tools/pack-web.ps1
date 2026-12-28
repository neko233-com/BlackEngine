#Requires -Version 7.7
param(
    [string]$Entry = "$PSScriptRoot/../web/Player.wang",
    [string]$BaseTexture = "",
    [string]$BaseAudio = "",
    [string]$OutDir = "",
    [string]$ModuleDirectory,
    [string]$UpdateUrl = "",
    [string]$PublicKey = "",
    [string]$PresentationUrl,
    [string]$PresentationPublicKey,
    [string]$PresentationChannel,
    [switch]$Bundle,
    [string]$AssetGroup = "",
    [ValidateRange(240,8192)][int]$Width=1920,
    [ValidateRange(240,8192)][int]$Height=1080,
    [string]$IconDir="$PSScriptRoot/../assets/branding/default",
    [string]$BaseScene = "",
    [string]$MainScene,
    [switch]$Game,
    [switch]$Sprites,
    [ValidateSet('', 'player-position')][string]$Hud='',
    [ValidatePattern('\A[0-9a-f]{64}\z')][string]$HotSchema,
    [System.Collections.IDictionary]$Identity,
    [int[]]$GamepadMap,
    [string]$Project,
    [string]$VirtualGeometry = "",
    [ValidateSet('auto','webgpu','webgl2')][string]$GraphicsBackend = 'auto',
    [ValidateSet('', 'low', 'medium', 'high', 'ultra')][string]$Quality = "",
    [string]$PostDigest,
    [int[]]$KeyboardMap
)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/player-boundary.ps1"
foreach ($path in $Entry,$BaseScene,$MainScene,$BaseTexture,$BaseAudio,$PublicKey,$PresentationPublicKey,"$IconDir/icon-192.png") {
    Assert-BePlayerInput $path
}
$root = Split-Path -Parent $PSScriptRoot
$presentation = $null
if ($PresentationUrl -or $PresentationPublicKey -or $PresentationChannel) {
    if (!$Game -or !$Project -or $HotSchema -or $GraphicsBackend -eq 'webgl2') {
        throw 'Presentation requires a formal WebGPU game project'
    }
    if (!$PresentationChannel) { $PresentationChannel='main' }
    $url=$null
    if (!$PresentationUrl -or !$PresentationPublicKey -or $PresentationChannel -cnotmatch '\A[a-z][a-z0-9_-]{0,31}\z' -or
        $PresentationUrl.Length -gt 1024 -or
        ![uri]::TryCreate($PresentationUrl,[UriKind]::Absolute,[ref]$url) -or
        $url.Scheme -cne 'https' -or !$url.Host -or $url.UserInfo -or $url.Query -or $url.Fragment) {
        throw 'Presentation requires an HTTPS root, channel and pinned P-256 SPKI'
    }
    $item=Get-Item -LiteralPath $PresentationPublicKey -Force
    if ($item.PSIsContainer -or $item.LinkType -or $item.Length -lt 1 -or $item.Length -gt 256) {
        throw 'Invalid presentation public key'
    }
    $bytes=[IO.File]::ReadAllBytes($item.FullName)
    $key=[Security.Cryptography.ECDsa]::Create()
    try {
        $used=0
        $key.ImportSubjectPublicKeyInfo($bytes,[ref]$used)
        if ($used -ne $bytes.Length -or $key.ExportParameters($false).Curve.Oid.Value -cne '1.2.840.10045.3.1.7') {
            throw 'Expected a P-256 presentation SPKI'
        }
    } finally { $key.Dispose() }
    $presentation=[ordered]@{url=$url.AbsoluteUri.TrimEnd('/')+'/';channel=$PresentationChannel
        spki=[Convert]::ToBase64String($bytes)}
}
$vgDir = ""
$vgPages = @()
$vgClusters = 0
if ($VirtualGeometry) {
    $vgDir = (Resolve-Path -LiteralPath $VirtualGeometry).Path
    $folder = Get-Item -LiteralPath $vgDir -Force
    if (!$folder.PSIsContainer -or $folder.LinkType) { throw 'VirtualGeometry requires a regular asset directory' }
    $manifestPath = Join-Path $vgDir 'virtual-geometry.json'
    $manifestFile = Get-Item -LiteralPath $manifestPath -Force
    if ($manifestFile.PSIsContainer -or $manifestFile.LinkType -or $manifestFile.Length -lt 1 -or $manifestFile.Length -gt 65536) {
        throw 'Invalid virtual-geometry.json manifest'
    }
    $manifest = Get-Content -Raw -LiteralPath $manifestPath | ConvertFrom-Json -AsHashtable
    if ($manifest.format -cne 'blackengine.vg/1' -or !($manifest.pages -is [array]) -or $manifest.pages.Count -lt 1 -or
        $manifest.pages.Count -gt 1048576) { throw 'Invalid virtual geometry manifest format' }
    $seen = @{}
    $sum = 0
    foreach ($row in $manifest.pages) {
        if ($row.id -isnot [long] -and $row.id -isnot [int]) { throw 'Virtual geometry page id must be an integer' }
        $id = [int64]$row.id
        if ($id -lt 1 -or $seen.ContainsKey($id)) { throw 'Duplicate or invalid virtual geometry page id' }
        $seen[$id] = $true
        $leaf = "page-$id.vgp"
        $file = Get-Item -LiteralPath (Join-Path $vgDir $leaf) -Force
        if ($file.PSIsContainer -or $file.LinkType -or $file.Length -ne [int64]$row.bytes -or
            $file.Length -lt 48 -or $file.Length -gt 268435456) { throw "Invalid virtual geometry page $id" }
        if ($row.clusterCount -isnot [long] -and $row.clusterCount -isnot [int]) { throw 'Invalid page cluster count' }
        $sum += [int64]$row.clusterCount
        $vgPages += $leaf
    }
    if ($sum -ne [int64]$manifest.clusters) { throw 'Virtual geometry cluster count mismatch' }
    $geoFile = Get-Item -LiteralPath (Join-Path $vgDir 'virtual-geometry.bin') -Force
    if ($geoFile.PSIsContainer -or $geoFile.LinkType -or $geoFile.Length -lt 40 -or $geoFile.Length -gt 1073741824) {
        throw 'Invalid virtual-geometry.bin geometry file'
    }
    $vgClusters = $sum
}
. "$PSScriptRoot/wang.ps1"
$wang = Get-Wang
$postVolume=$null
$postStart=$null
if ($PSBoundParameters.ContainsKey('Project') -or $PSBoundParameters.ContainsKey('PostDigest')) {
    if (!$Game -or !$Project) { throw 'Web Post Processing requires -Game and -Project' }
    $postVolume=& "$PSScriptRoot/read-post-settings.ps1" -Project $Project -Digest ([ref]$postStart)
    if ($PSBoundParameters.ContainsKey('PostDigest') -and $PostDigest -cne [string]$postStart) {
        throw 'Post Processing changed during staging. Rebuild the player.'
    }
}
if ($PSBoundParameters.ContainsKey('GamepadMap') -and !$Game) { throw 'GamepadMap requires -Game' }
if ($PSBoundParameters.ContainsKey('KeyboardMap') -and !$Game) { throw 'KeyboardMap requires -Game' }
if ($Game) {
    $GamepadMap = & "$PSScriptRoot/gamepad-map.ps1" -Map $GamepadMap
    if ($Project -and !$PSBoundParameters.ContainsKey('KeyboardMap')) {
        $KeyboardMap = & "$PSScriptRoot/keyboard-map.ps1" -Project $Project -Sprites:$Sprites
    } else {
        $KeyboardMap = & "$PSScriptRoot/keyboard-map.ps1" -Map $KeyboardMap -Sprites:$Sprites
    }
    if (!$Identity) { throw 'Web project builds require -Identity' }
    $Identity = & "$PSScriptRoot/player-identity.ps1" -Identity $Identity
} elseif ($PSBoundParameters.ContainsKey('Identity')) {
    throw 'Web identity requires -Game'
}
if ($Sprites -and (!$Game -or !$BaseTexture)) { throw 'Sprites require -Game and a BTX1 -BaseTexture atlas' }
if ($Hud -and (!$Game -or $Sprites)) { throw 'Player-position HUD requires 3D project gameplay' }
if ($Game -and (!$BaseScene -or !$PSBoundParameters.ContainsKey('Entry'))) {
    throw 'Web project builds require -BaseScene and a staged -Entry'
}
if ($PSBoundParameters.ContainsKey('BaseScene') -and
    ([string]::IsNullOrWhiteSpace($BaseScene) -or ![IO.Path]::IsPathFullyQualified($BaseScene))) {
    throw 'BaseScene requires an absolute .bemesh path'
}
if (!$OutDir) { $OutDir = Join-Path $root ($Game ? "dist/projects/$($Identity.applicationId)/web" : 'dist/web') }
$OutDir = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutDir)
$compile=@{}
if ($HotSchema) {
    # Private staging directory of web/build-reload.ps1 only. Do not permit
    # the snapshot ABI in distribution directories or network update builds.
    $webBuild = Get-BeCacheRoot
    $profile = Split-Path -Parent $OutDir
    if (!$Game -or $Bundle -or $UpdateUrl -or $PublicKey -or
        (Split-Path -Leaf $OutDir) -cne 'site' -or (Split-Path -Leaf $profile) -cnotmatch '\Arun-[0-9a-f]{32}\z' -or
        [IO.Path]::GetFullPath((Split-Path -Parent $profile)) -ne [IO.Path]::GetFullPath($webBuild) -or
        (Get-Item -LiteralPath $profile).LinkType -or (Get-Item -LiteralPath $webBuild).LinkType -or
        ![IO.File]::Exists("$profile/.be-owner") -or (Get-Item -LiteralPath "$profile/.be-owner" -Force).LinkType -or
        [IO.Path]::Exists($OutDir)) {
        throw 'Snapshot ABI requires an isolated web/build-reload.ps1 staging directory'
    }
    $compile.HotSchema=$HotSchema
}

$config = 'null'
if ($AssetGroup -and (!$Bundle -or $AssetGroup -cnotmatch '\A[a-z][a-z0-9_-]{0,31}\z')) {
    throw 'AssetGroup requires -Bundle and a valid lower-case BPK2 package ID.'
}
if ($Bundle -or $UpdateUrl -or $PublicKey) {
    if (!$UpdateUrl -or !$PublicKey) { throw 'Specify both -UpdateUrl and -PublicKey.' }
    $url = [uri]$UpdateUrl
    if (!$url.IsAbsoluteUri -or !$url.Host -or $url.Query -or $url.Fragment -or $url.UserInfo -or
        !($url.Scheme -eq 'https' -or ($url.Scheme -eq 'http' -and $url.IsLoopback))) {
        throw 'UpdateUrl must be an HTTPS root without credentials/query/fragment (HTTP loopback for tests only).'
    }
    $spki = [IO.File]::ReadAllBytes((Resolve-Path -LiteralPath $PublicKey).Path)
    $key = [Security.Cryptography.ECDsa]::Create()
    try {
        $read = 0
        $key.ImportSubjectPublicKeyInfo($spki, [ref]$read)
        if ($read -ne $spki.Length -or $key.ExportParameters($false).Curve.Oid.Value -ne '1.2.840.10045.3.1.7') {
            throw 'Expected P-256 public key (SPKI DER).'
        }
    } finally { $key.Dispose() }
    $config = [ordered]@{
        url = $url.AbsoluteUri.TrimEnd('/') + '/'
        spki = [Convert]::ToBase64String($spki)
        bundle = $Bundle.IsPresent
        assetGroup = $AssetGroup
    } | ConvertTo-Json -Compress
}

$hostFiles = @('index.html', 'player.mjs', 'graphics.mjs', 'virtual_shadow_map_3d.mjs', 'player_vsm.wgsl', 'rt_accel.mjs', 'rt_probe.wgsl', 'temporal_gi.wgsl', 'visibility_buffer.mjs', 'visibility_buffer.wgsl', 'virtual-geometry-cull-mask.wgsl', 'live_clusters.mjs', 'webgl2.mjs', 'geometry.mjs', 'behavior.mjs', 'audio.mjs', 'updates.mjs', 'bundle.mjs', 'assetbundle.mjs', 'asset_cache.mjs', 'texture_runtime.mjs', 'scene-updates.mjs', 'player.wgsl', 'virtual-geometry.wgsl', 'virtual_geometry.mjs')
$logger=& "$PSScriptRoot/read-logger-settings.ps1" -Project $Project
$hostFiles += 'media.mjs','logger.mjs'
$live2d=$null
if($Project -and [IO.File]::Exists("$Project/vendor/BlackEngine-Live2D/be-live2d.json")){
    $live2d=& "$PSScriptRoot/live2d-package.ps1" -Project $Project -Action resolve
    if($live2d.enabled){$hostFiles+='live2d.mjs'}
}
if ($logger.DebugConsole) { $hostFiles+='DebugConsole.mjs' }
$presentationHost = @('presentation.mjs','presentation-render.mjs','presentation-wasm.mjs')
$presentationData = @('presentation.json','presentation-embed.wasm','presentation.wanglib')
if ($presentation) { $hostFiles += $presentationHost }
$standard = @('bundle.json','wang_wasm.wasm','wang.pack.json')
$common = $hostFiles + @('app-icon.png','updates.json','base.betex','base.beaudio','preload.json')
$gameFiles = @('game.mjs','gameplay.mjs','gameplay.wasm')
$moduleNames = @('modules.json','gameplay.pack.json','gameplay.wanglib')
$known = $common + $standard + $gameFiles + @('base.bemesh','main.bemesh','sprites.wgsl','particles.mjs','post.mjs','virtual-geometry.wgsl','virtual-geometry.json','virtual-geometry.bin','virtual_shadow_map_3d.mjs','player_vsm.wgsl','rt_accel.mjs','rt_probe.wgsl','temporal_gi.wgsl','visibility_buffer.mjs','visibility_buffer.wgsl','virtual-geometry-cull-mask.wgsl', 'live_clusters.mjs') + 'scene-worker.mjs'
$known+=@('be-media.json','be-cursor.webp','be-cursor.png','be-video.mp4')
$known+='DebugConsole.mjs'
$known+=@('live2d.mjs','be-live2d.bin','be-live2d-core.mjs','be-live2d-LICENSE.txt')
$known+=$presentationHost+$presentationData
if ($ModuleDirectory) { $known+=$moduleNames }
if ($Sprites) {
    $hostFiles = @($hostFiles -ne 'player.wgsl') + 'sprites.wgsl'
    $common = @($common -ne 'player.wgsl') + 'sprites.wgsl'
}
$files = if ($BaseScene) { $common + 'base.bemesh' } else { $common + $standard }
if ($BaseScene -and !$Game) { $files += 'wang_wasm.wasm' }
if ($Game) { $files += $gameFiles }
if ($MainScene) { $files += 'main.bemesh' }
if (Test-Path -LiteralPath $OutDir) {
    $folder = Get-Item -LiteralPath $OutDir -Force
    if (!$folder.PSIsContainer -or $folder.LinkType) { throw 'Expected a dedicated web output directory.' }
    foreach ($item in Get-ChildItem -LiteralPath $OutDir -Force) {
        if (($item.Name -cnotin $known -and $item.Name -notmatch '\Apage-[0-9]+\.vgp\z') -or $item.PSIsContainer -or $item.LinkType) {
            throw "Use a dedicated web output directory: unexpected item $($item.Name)"
        }
    }
}

# Never publish the CLI's generated playground, even if a build fails halfway.
$webRun = New-BeRunCache
$previousRuntime=[Environment]::GetEnvironmentVariable('WANG_WASM_RUNTIME','Process')
try {
    $stage = [IO.Directory]::CreateDirectory("$($webRun.FullName)/web").FullName
    $built=$null
    # Demo3D and the optional Live2D package import JsonWire. The older CLI's embedded
    # browser runtime cannot resolve that package. Use the reviewed SDK bytes
    # for the entire Player build without changing the selected compiler.
    if($presentation -or ($Game -and $Project -and (!$Sprites -or ($live2d -and $live2d.enabled)))){
        $built=& "$root/web/build-presentation.ps1" -Stage $stage -GameplayOnly:(!$presentation) | ConvertFrom-Json
        if((Get-BeSha256File $wang) -cne $built.compilerSha256 -or
            (Get-BeSha256File $built.gameplayRuntime) -cne $built.gameplaySha256){
            throw 'Web Player SDK inputs changed before compilation'
        }
        $env:WANG_WASM_RUNTIME=$built.gameplayRuntime
        $compile.ExpectedRuntimeSha256=$built.gameplaySha256
    }
    Assert-BeWasmHost $wang
    if ($ModuleDirectory) {
        if (!$Game -or !$Identity) { throw 'Module inventory requires a project player' }
        $set=Read-BePlayerModules $ModuleDirectory 'web' $Identity.applicationId $Identity.version $Identity.build
        $expectedModules=$set.Manifest
        foreach ($leaf in $moduleNames) { [IO.File]::WriteAllBytes("$stage/$leaf",$set.Files[$leaf]) }
        $files+=$moduleNames
    }
    if ($PSBoundParameters.ContainsKey('MainScene')) {
        $mainData=& "$PSScriptRoot/read-main-mesh.ps1" -BaseScene $BaseScene -MainScene $MainScene
        [IO.File]::WriteAllBytes("$stage/main.bemesh",$mainData)
    }
    if ($BaseScene) {
        $source = Get-Item -LiteralPath $BaseScene -Force
        if ($source.PSIsContainer -or $source.LinkType -or $source.Extension -cne '.bemesh' -or
            $source.Length -lt 216 -or $source.Length -gt 138674680) {
            throw 'Expected a regular BE2 or BEM3 .bemesh file of 216..138674680 bytes'
        }
        $head = [byte[]]::new(4)
        $fs = [IO.File]::OpenRead($source.FullName)
        try { $null = $fs.ReadExactly($head, 0, 4) } finally { $fs.Dispose() }
        $bem3 = [Text.Encoding]::ASCII.GetString($head) -ceq 'BEM3'
        if (!$bem3 -and ($source.Length -gt 8650836 -or ($source.Length - 84) % 132)) {
            throw 'Expected a regular BE2 .bemesh file of 216..8650836 bytes'
        }
        if ($bem3 -and $source.Length -lt 244) { throw 'Truncated BEM3 scene' }
        Copy-Item -LiteralPath $source.FullName -Destination "$stage/base.bemesh"
        $digest = (Get-FileHash -LiteralPath "$stage/base.bemesh" -Algorithm SHA256).Hash.ToLowerInvariant()
    } else {
        $wang = Get-Wang
        try {
            Invoke-BeProcess $wang @('build',$Entry,'--target','wasm','--mode','app','-o',$stage,'--strip-editor') 600 |
                Where-Object { $_ -notlike 'wang wasm: serve it with*' }
        } catch { throw "Web build failed: $_" }
    }
    # Export only the loader program. Standard and game packages already
    # contain this compiler's Web runtime. Baked scenes alone need a copy.
    $loaderDir = Join-Path $webRun.FullName 'preload'
    Invoke-BeProcess $wang @('build',"$root/web/AssetPreload.wang",'--target','wasm','--mode','app','-o',$loaderDir,'--strip-editor') 600 |
        Where-Object { $_ -notlike 'wang wasm: serve it with*' }
    if($built -and (Get-BeSha256File "$loaderDir/wang_wasm.wasm") -cne $built.gameplaySha256){
        throw 'The preload compiler output differs from the reviewed Web SDK'
    }
    Copy-Item -LiteralPath "$loaderDir/bundle.json" -Destination "$stage/preload.json"
    if ($BaseScene -and !$Game) {
        Copy-Item -LiteralPath "$loaderDir/wang_wasm.wasm" -Destination $stage
    }
    $loaderHash = (Get-FileHash -LiteralPath "$stage/preload.json" -Algorithm SHA256).Hash.ToLowerInvariant()
    foreach ($name in $hostFiles) {
        Copy-Item -LiteralPath (Join-Path $root "web/$name") -Destination $stage -Force
    }
    if ($vgDir) {
        Copy-Item -LiteralPath "$root/web/virtual-geometry.wgsl" -Destination "$stage/virtual-geometry.wgsl" -Force
        Copy-Item -LiteralPath (Join-Path $vgDir 'virtual-geometry.json') -Destination "$stage/virtual-geometry.json" -Force
        Copy-Item -LiteralPath (Join-Path $vgDir 'virtual-geometry.bin') -Destination "$stage/virtual-geometry.bin" -Force
        foreach ($leaf in $vgPages) { Copy-Item -LiteralPath (Join-Path $vgDir $leaf) -Destination (Join-Path $stage $leaf) -Force }
        $files += @('virtual-geometry.wgsl','virtual-geometry.json','virtual-geometry.bin') + $vgPages
    }
    Copy-Item -LiteralPath "$IconDir/icon-192.png" -Destination "$stage/app-icon.png"
    $loggerModule=[IO.File]::ReadAllText("$stage/logger.mjs").Replace('let mask = 14;', "let mask = $($logger.mask);")
    [IO.File]::WriteAllText("$stage/logger.mjs",$loggerModule)
    if ($logger.DebugConsole) {
        $playerModule='import "./DebugConsole.mjs";'+[char]10+[IO.File]::ReadAllText("$stage/player.mjs")
        [IO.File]::WriteAllText("$stage/player.mjs",$playerModule)
    }
    $html = [IO.File]::ReadAllText("$stage/index.html")
    $html = $html.Replace('<canvas ',('<canvas data-preload="{0}" ' -f $loaderHash))
    if ($GraphicsBackend -ne 'auto') {
        $html = $html.Replace('<canvas ', ('<canvas data-graphics-backend="' + $GraphicsBackend.ToLowerInvariant() + '" '))
    }
    if ($Project) {
        if($live2d -and $live2d.enabled){
            $runtime=& "$PSScriptRoot/live2d-runtime.ps1" -Target web
            [IO.File]::Copy($runtime.web,"$stage/be-live2d-core.mjs")
            [IO.File]::Copy((Join-Path (Split-Path $runtime.web) 'LICENSE'),"$stage/be-live2d-LICENSE.txt")
            if((Get-BeSha256File "$stage/be-live2d-core.mjs") -cne $runtime.webSha256 -or
                (Get-BeSha256File "$stage/be-live2d-LICENSE.txt") -cne $runtime.licenseSha256){throw 'Live2D Web runtime changed'}
            [IO.File]::AppendAllText("$stage/be-live2d-core.mjs","`nexport default PurismCore;`n")
            $files+=@('be-live2d-core.mjs','be-live2d-LICENSE.txt')
        }
        if($live2d -and $live2d.enabled -and $live2d.model){
            $null=& "$PSScriptRoot/live2d-asset.ps1" -Project $Project -Asset $live2d.model -WebStage $stage
            $files+='be-live2d.bin'
        }
        . "$PSScriptRoot/stage-media.ps1"
        $mediaFiles=@(Copy-BePlayerMedia $Project $stage)
        if ($mediaFiles.Count) {
            $files+=$mediaFiles
            $html=$html.Replace('<canvas ','<canvas data-media ')
        }
    }
    if ($vgDir) { $html = $html.Replace('<canvas ', '<canvas data-virtual-geometry ') }
    if ($Project -and !$Sprites) {
        $settings=Get-Content -LiteralPath "$Project/blackengine.project.json" -Raw | ConvertFrom-Json -AsHashtable
        if ($settings.render -and $settings.render.dynamicGi -eq $true -and !$Quality) {
            $Quality='high'
        }
        if ($settings.render -and $settings.render.virtualGeometry -eq $true) {
            $html=$html.Replace('<canvas ','<canvas data-geometry-pages="1" ')
        }
    }
    if ($Quality) { $html = $html.Replace('<canvas ', ('<canvas data-quality="' + $Quality + '" ')) }
    if ($Game) {
        if ($Hud -eq 'player-position') { $html = $html.Replace('<canvas ', '<canvas data-player-position-hud ' ) }
        if (($postVolume -and $postVolume.enabled) -or $presentation) {
            # Share the native mini-game shader and resource lifecycle; change only its export.
            $source = [IO.File]::ReadAllText("$root/minigame/runtime/post.js").TrimEnd()
            $marker = 'module.exports={validatePost,createPost};'
            if (!$source.EndsWith($marker,[StringComparison]::Ordinal)) { throw 'Unexpected WebGPU post module exports' }
            $esm = $source.Substring(0,$source.Length-$marker.Length) + "export {validatePost,createPost};`n"
            [IO.File]::WriteAllText("$stage/post.mjs",$esm)
            & node --check "$stage/post.mjs"
            if ($LASTEXITCODE) { throw 'Invalid WebGPU post module' }
            $files += 'post.mjs'
            if ($postVolume -and $postVolume.enabled) {
                # Only the validated schema, booleans and integers go into this attribute.
                $volume = $postVolume | ConvertTo-Json -Compress
                $html = $html.Replace('<canvas ',"<canvas data-post='$volume' ")
            }
        }
        if ($presentation) {
            $document=[ordered]@{feed=$presentation;runtimeSha256=$built.runtimeSha256;archiveSha256=$built.archiveSha256}
            [IO.File]::WriteAllText("$stage/presentation.json",($document|ConvertTo-Json -Depth 4 -Compress))
            $hash=Get-BeSha256File "$stage/presentation.json"
            $html=$html.Replace('<canvas ',('<canvas data-presentation="{0}" ' -f $hash))
            $files+=$presentationData
        }
        & "$root/web/compile-game.ps1" -Wang $wang -Entry $Entry -Stage $stage `
            -Sprites:$Sprites -ProjectGameplay:([bool]$Project) -Width $Width -Height $Height `
            -LoggerMask $logger.mask -DebugConsole:$logger.DebugConsole @compile
        if($built -and (Get-BeSha256File $wang) -cne $built.compilerSha256){
            throw 'Wang compiler changed during the Web Player build'
        }
        if ([IO.File]::Exists("$stage/particles.mjs")) { $files += 'particles.mjs' }
        $hostSource = [IO.File]::ReadAllText("$root/web/game.mjs")
        $marker = 'const gamepadMap = standardPad;'
        if ($hostSource.Split($marker,[StringSplitOptions]::None).Length -ne 2) {
            throw 'Expected exactly one Web gamepad assignment'
        }
        $hostSource = $hostSource.Replace($marker,"const gamepadMap = [$($GamepadMap -join ',')];")
        $marker = 'const keyboardMap = null;'
        if ($hostSource.Split($marker,[StringSplitOptions]::None).Length -ne 2) {
            throw 'Expected exactly one Web keyboard assignment'
        }
        $hostSource = $hostSource.Replace($marker,"const keyboardMap = [$($KeyboardMap -join ',')];")
        [IO.File]::WriteAllText("$stage/game.mjs",$hostSource)
        $gameHash = (Get-FileHash -LiteralPath "$stage/gameplay.wasm" -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($Sprites) { $html = $html.Replace('<canvas ', '<canvas data-sprites ') }
        $attributes = 'data-application-id="{0}" data-app-version="{1}" data-app-build="{2}" data-update-protocol="BEP1"' -f $Identity.applicationId,$Identity.version,$Identity.build
        $html = $html.Replace('<canvas ',"<canvas $attributes ")
        if ($ModuleDirectory) {
            $html=$html.Replace('<canvas ',('<canvas data-modules="{0}" ' -f $expectedModules.inventorySha256))
        }
        $html = $html.Replace('<canvas ',('<canvas data-game="{0}" ' -f $gameHash))
    }
    if ($BaseScene) {
        $html = $html.Replace('<canvas ',('<canvas data-base-scene="{0}" ' -f $digest))
    }
    $ratio = (100.0*$Width/$Height).ToString('0.########',[Globalization.CultureInfo]::InvariantCulture)
    $html = $html.Replace('177.77778vh',"${ratio}vh").Replace('aspect-ratio:16/9',"aspect-ratio:$Width/$Height")
    $html = $html.Replace('width="1920" height="1080"',('width="{0}" height="{1}"' -f $Width,$Height))
    if ($Game) {
        # Last substitution: the title is text, not markup or a template token.
        $title = [Net.WebUtility]::HtmlEncode($Identity.title)
        $html = $html.Replace('<title>BlackEngine · WebGPU</title>',"<title>$title</title>")
    }
    [IO.File]::WriteAllText("$stage/index.html",$html)
    [IO.File]::WriteAllText((Join-Path $stage 'updates.json'), $config)
    $base = Join-Path $stage 'base.betex'
    if ($BaseTexture) {
        $source = Get-Item -LiteralPath $BaseTexture
        if ($source.Length -lt 16 -or $source.Length -gt 16777228) { throw 'Invalid BTX1/BTX2 size' }
        Copy-Item -LiteralPath $source.FullName -Destination $base
    } else {
        # 1x1 opaque white BTX1: replacing a textured build must not retain old pixels.
        [IO.File]::WriteAllBytes($base, [byte[]](66,84,88,49, 1,0,0,0, 1,0,0,0, 255,255,255,255))
    }
    $bank = Join-Path $stage 'base.beaudio'
    if ($BaseAudio) {
        $source = Get-Item -LiteralPath $BaseAudio
        if ($source.Length -lt 24 -or $source.Length -gt 6291456) { throw 'Invalid BAK1 size' }
        Copy-Item -LiteralPath $source.FullName -Destination $bank
    } else {
        # BAK1, 48000 Hz, one clip (id 1), one silent stereo frame.
        [IO.File]::WriteAllBytes($bank, [byte[]](66,65,75,49, 128,187,0,0, 1,0,0,0, 1,0,0,0, 1,0,0,0, 0,0,0,0))
    }
    & node (Join-Path $root 'web/verify-player.mjs') $stage
    if ($LASTEXITCODE) { throw "Wang scene validation failed: $LASTEXITCODE" }
    if ($Project) {
        $postEnd=$null
        $null=& "$PSScriptRoot/read-post-settings.ps1" -Project $Project -Digest ([ref]$postEnd)
        if ($postEnd -cne $postStart) { throw 'Post Processing changed during build. Rebuild the player.' }
        $keyboardEnd = & "$PSScriptRoot/keyboard-map.ps1" -Project $Project -Sprites:$Sprites
        if (($keyboardEnd -join ',') -cne ($KeyboardMap -join ',')) { throw 'Keyboard bindings changed during build. Rebuild the player.' }
    }
    foreach ($name in $files) { Assert-BePlayerInput (Join-Path $stage $name) }
    if ($ModuleDirectory) { Assert-BePublishedModules $stage $expectedModules }
    New-Item -ItemType Directory -Path $OutDir -Force | Out-Null
    # Keep the previous valid build on a failed verification. The HTML
    # declares the source; never sniff for an optional mesh in a reused dir.
    foreach ($name in (@($files -cne 'index.html') + 'index.html')) {
        $src=Join-Path $stage $name
        $dst=Join-Path $OutDir $name
        if ([IO.File]::Exists($dst) -and ([IO.FileInfo]$dst).Length -eq ([IO.FileInfo]$src).Length -and
            (Get-BeSha256File $src) -ceq (Get-BeSha256File $dst)) {continue}
        $pending=Join-Path $OutDir ('.be-web-'+[guid]::NewGuid().ToString('N'))
        try {
            [IO.File]::Copy($src,$pending)
            [IO.File]::Move($pending,$dst,$true)
        } finally { [IO.File]::Delete($pending) }
    }
    foreach ($name in $known | Where-Object { $_ -cnotin $files }) {
        [IO.File]::Delete((Join-Path $OutDir $name))
    }
    foreach ($old in Get-ChildItem -LiteralPath $OutDir -Filter 'page-*.vgp' -File -Force) {
        if ($old.Name -cnotin $vgPages) { [IO.File]::Delete($old.FullName) }
    }
} finally {
    [Environment]::SetEnvironmentVariable('WANG_WASM_RUNTIME',$previousRuntime,'Process')
    Close-BeRunCache $webRun
}
"WebGPU / WebGL2 HTML: $(Join-Path $OutDir 'index.html')"
