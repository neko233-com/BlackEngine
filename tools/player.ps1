#requires -Version 7.5
# Stage only engine sources. Never change the checkout to switch build profiles.
param(
    [Parameter(Mandatory,Position=0)][ValidateSet('windows','macos','linux','android','ios','web')][string]$Target,
    [string]$Scene = "$PSScriptRoot/../assets/player.scene.json",
    [string]$Graph,
    [string]$Project,
    [ValidateSet('default','disabled','low','medium','high')][string]$StripLevel='default',
    [string]$IconSvg,
    [string]$Device,
    [ValidateRange(240,8192)][int]$Width=1920,
    [ValidateRange(240,8192)][int]$Height=1080,
    [switch]$Portrait,
    [string]$OutDir,
    [string]$UpdateUrl,
    [string]$PublicKey,
    [string]$PresentationUrl,
    [string]$PresentationPublicKey,
    [string]$PresentationChannel,
    [string]$SignedCodeUrl,
    [string]$SignedCodePublicKey,
    [string]$SignedCodeChannel,
    [long]$SignedCodeMinimumEpoch,
    [switch]$VerifyInstall,
    [switch]$AppBundle,
    [string]$Bundletool,
    [switch]$PreviewOnly,
    [switch]$WatchCode,
    [switch]$EditorPlay,
    [switch]$Development,
    [string]$Keystore,
    [string]$KeyAlias,
    [string]$Texture,
    [string]$Audio,
    [string]$AssetGroup,
    [string]$AuditProfile,
    [switch]$Bundle,
    [string]$GraphicsBackend='auto',
    [switch]$ReadbackOnly,
    [string]$CompareProject,
    [switch]$AdaptiveDisplay,
    [switch]$Msaa4,
    [switch]$WideEmbeddedPng
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/player-boundary.ps1"
foreach ($path in $Graph,$Scene,$IconSvg,$Texture,$Audio,$PublicKey,$PresentationPublicKey,$SignedCodePublicKey) { Assert-BePlayerInput $path }
. "$PSScriptRoot/wang.ps1"
$root = Split-Path -Parent $PSScriptRoot
$cacheRoot="$root/build"
if (Get-BeInstalledBundle) {
    . "$PSScriptRoot/bootstrap/runtime.ps1"
    . "$PSScriptRoot/player-host.ps1"
    $cacheRoot=Join-Path (Get-BeInstalledData) 'build'
    $null=Get-Wang
    $node=Get-BePlayerNode -Ensure
    $env:PATH=(Split-Path $node)+[IO.Path]::PathSeparator+$env:PATH
}
$comparison=$PSBoundParameters.ContainsKey('CompareProject')
if ($AdaptiveDisplay -and ($Target -ne 'windows' -or !$Project -or $EditorPlay -or $ReadbackOnly -or $comparison)) {
    throw 'AdaptiveDisplay requires a Windows project Player outside Editor Play and readback-only modes'
}
if ($Msaa4 -and ($Target -ne 'windows' -or !$Project -or $EditorPlay -or $ReadbackOnly -or $comparison)) {
    throw 'Msaa4 requires a Windows 3D project Player outside Editor Play and readback-only modes'
}
if ($Msaa4 -and $GraphicsBackend -notin 'auto','dx12','d3d12') {
    throw 'Msaa4 requires the Windows D3D12 backend'
}
if ($WideEmbeddedPng -and ($Target -ne 'windows' -or !$Project -or $EditorPlay -or $ReadbackOnly -or $comparison -or $Bundle)) {
    throw 'WideEmbeddedPng requires a Windows project Player outside Editor Play, readback and bundle modes'
}
$presentationOptions=@{}
$signedCodeOptions=@{}
$presentationRequested=$PSBoundParameters.ContainsKey('PresentationUrl') -or $PSBoundParameters.ContainsKey('PresentationPublicKey') -or $PSBoundParameters.ContainsKey('PresentationChannel')
$signedCodeRequested=$PSBoundParameters.ContainsKey('SignedCodeUrl') -or $PSBoundParameters.ContainsKey('SignedCodePublicKey') -or $PSBoundParameters.ContainsKey('SignedCodeChannel') -or $PSBoundParameters.ContainsKey('SignedCodeMinimumEpoch')
if ($WideEmbeddedPng -and ($presentationRequested -or $signedCodeRequested -or $WatchCode)) {
    throw 'WideEmbeddedPng is limited to the static embedded Player path'
}
if($presentationRequested -or $signedCodeRequested){
    if(!$Project -or $PreviewOnly -or $WatchCode -or $ReadbackOnly -or $comparison -or $AuditProfile){
        throw 'Online update channels require a formal project Player build'
    }
}
if($presentationRequested){
    if($Target -notin 'windows','macos','ios','android','linux','web'){throw "Presentation channel is unavailable for $Target Player"}
    if(!$PresentationUrl -or !$PresentationPublicKey){throw 'PresentationUrl requires PresentationPublicKey'}
    if(!$PresentationChannel){$PresentationChannel='main'}
    $presentationOptions=@{PresentationUrl=$PresentationUrl;PresentationPublicKey=$PresentationPublicKey;PresentationChannel=$PresentationChannel}
}
if($signedCodeRequested){
    if($Target -eq 'ios'){throw 'The iOS App Store profile accepts presentation data only. Ship code changes in an App Store build.'}
    if($Target -notin 'linux','macos','windows','android'){throw "Signed code channel is unavailable for $Target Player"}
    if(!$SignedCodeUrl -or !$SignedCodePublicKey -or !$SignedCodeChannel -or $SignedCodeMinimumEpoch -lt 1){
        throw 'Signed code requires a URL, pinned publisher key, channel and positive base epoch'
    }
    $signedCodeOptions=@{SignedCodeUrl=$SignedCodeUrl;SignedCodePublicKey=$SignedCodePublicKey
        SignedCodeChannel=$SignedCodeChannel;SignedCodeMinimumEpoch=$SignedCodeMinimumEpoch}
}
$audit=@{}
if ($PSBoundParameters.ContainsKey('StripLevel') -and (!$Project -or $WatchCode -or $ReadbackOnly -or $comparison)) {
    throw 'StripLevel requires a project distribution build without trusted source reload, comparison or readback-only mode'
}
if($PSBoundParameters.ContainsKey('AuditProfile')){
    if(!$Project -or !$AuditProfile -or $Bundle -or $WatchCode -or $UpdateUrl -or $PublicKey -or $comparison -or $ReadbackOnly){
        throw 'AuditProfile requires a project and a fixed local asset set without live updates, comparison or readback-only mode'
    }
    $audit.AuditProfile=$AuditProfile
}
if ($EditorPlay -and (!$WatchCode -or !$PreviewOnly -or !$Project -or $Target -ne 'windows')) {
    throw 'EditorPlay requires a Windows -PreviewOnly -WatchCode -Project build'
}
if ($comparison) {
    if ($Target -ne 'android' -or !$PreviewOnly -or !$Project -or !$CompareProject) {
        throw 'CompareProject requires android -PreviewOnly -Project and a separate gameplay copy'
    }
    foreach ($key in $PSBoundParameters.Keys) {
        if ($key -notin 'Target','Project','CompareProject','PreviewOnly','OutDir','Device','Width','Height','Portrait','AssetGroup') {
            throw "Android comparison is offline and development-only; cannot combine with $key"
        }
    }
    if (!$OutDir) { $OutDir="$root/build/android-preview/$([guid]::NewGuid().ToString('N'))" }
    $OutDir=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutDir)
    $previewId=& "$PSScriptRoot/android/preview/output.ps1" -OutDir $OutDir
    $CompareProject=(Get-Item -LiteralPath $CompareProject -Force).FullName
}
if ($Target -eq 'windows') {
    $operation = if ($ReadbackOnly) { 'scene-readback' } else { 'package' }
    $graphics = & "$PSScriptRoot/windows/graphics.ps1" -Backend $GraphicsBackend -Operation $operation
} elseif ($Target -eq 'linux') {
    if ($ReadbackOnly) { throw 'Use tests/VulkanX11Probe.wang for the Linux Vulkan presentation probe' }
    if ($GraphicsBackend -notin 'auto','vulkan') { throw 'Linux Player requires the Vulkan graphics backend' }
    if (!$IsLinux -or [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne 'X64' -or
        [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') {
        throw 'Linux Vulkan Player builds require a native x64 Linux host'
    }
    if ($Bundle -or $UpdateUrl -or $PublicKey) { throw 'Linux Vulkan Player currently packages a fixed local asset set' }
} elseif ($Target -eq 'macos') {
    if ($GraphicsBackend -notin 'auto','metal') { throw 'macOS Player requires the Metal graphics backend' }
    if (!$IsMacOS -or [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne 'Arm64' -or
        [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'Arm64') {
        throw 'macOS Metal Player builds require a native Apple Silicon arm64 host'
    }
    if (!$Project) { throw 'macOS Metal Player requires a gameplay project with a cooked BE2 scene and WBC gameplay' }
    if ($Bundle -or $UpdateUrl -or $PublicKey -or $PreviewOnly -or $WatchCode -or $ReadbackOnly -or $VerifyInstall) {
        throw 'macOS Metal Player currently packages one fixed local gameplay project'
    }
    . "$PSScriptRoot/apple/metal-host-lock.ps1"
    $null=Resolve-BeMacMetalHost -Editor "$root/editor"
} elseif ($Target -eq 'android') {
    if ($ReadbackOnly) { throw 'Android Player does not support ReadbackOnly' }
    if ($GraphicsBackend -notin 'auto','vulkan') { throw 'Android Player requires the Vulkan graphics backend' }
} elseif ($ReadbackOnly) {
    throw 'Hardware readback requires the Windows Player'
} elseif ($Target -eq 'ios' -and $GraphicsBackend -notin 'auto','metal') {
    throw 'iOS Player requires the Metal graphics backend'
} elseif ($Target -eq 'web' -and $GraphicsBackend -notin 'auto','webgpu','webgl2') {
    throw 'Web Player requires auto, WebGPU or WebGL2'
}
if ($ReadbackOnly) {
    # Resolve assets only. No project source, hooks, installer or feed runs here.
    foreach ($key in $PSBoundParameters.Keys) {
        if ($key -notin 'Target','Project','Graph','Scene','AssetGroup','ReadbackOnly','GraphicsBackend') {
            throw "ReadbackOnly cannot be combined with $key"
        }
    }
    $sources = @($PSBoundParameters.Keys | Where-Object { $_ -in 'Scene','Graph','Project' })
    if ($sources.Count -gt 1) { throw 'Readback requires just one scene, graph or project' }
    $tint = ''
    if ($Project -or $Graph) {
        $plan = if ($Project) { & "$PSScriptRoot/project-graph.ps1" -Project $Project -AssetGroup $AssetGroup }
                else { & "$PSScriptRoot/read-graph.ps1" -Graph $Graph -AssetGroup $AssetGroup }
        $Scene=$plan.Selected.scene
        $tint=$plan.Selected.rgb
    } elseif ($AssetGroup -or $sources -contains 'Project' -or $sources -contains 'Graph') {
        throw 'Readback requires a valid graph or project'
    }
    & $graphics.Entry -Scene $Scene -Tint $tint
    return
}
if ($Bundletool -and !$AppBundle) { throw 'Bundletool requires -AppBundle' }
if ($AppBundle -and ($Target -ne 'android' -or $VerifyInstall)) {
    throw 'AppBundle requires android; use tools/android/test-app-bundle.ps1 for isolated split installation'
}
if ($WatchCode -and (!$Project -or !$PreviewOnly -or $Target -ne 'windows' -or $UpdateUrl -or $PublicKey -or $Bundle)) {
    throw 'WatchCode requires a local Windows PreviewOnly game project'
}
if ($PreviewOnly -and !$comparison -and ($Target -ne 'windows' -or !$OutDir -or $VerifyInstall)) {
    throw 'PreviewOnly requires a local Windows session or an Android comparison'
}
$sprites = $false
$identity = $null
$androidIdentity = @{}
$pinnedGroup = $AssetGroup
if ($PSBoundParameters.ContainsKey('Project')) {
    if (!$Project) { throw 'Specify a project directory' }
    foreach ($key in 'Graph','Scene','Audio','Texture') {
        if ($PSBoundParameters.ContainsKey($key)) { throw "Project cannot be combined with $key" }
    }
    $folder = Get-Item -LiteralPath $Project -Force
    if (!$folder.PSIsContainer -or $folder.LinkType) { throw 'Expected a local game directory' }
    $Project = $folder.FullName
    foreach ($name in 'blackengine.project.json','assets','assets/game.graph.json','src') {
        if (![IO.Path]::Exists("$Project/$name")) { throw "Missing $name (create a gameplay project or add the Wang entry)" }
        if ((Get-Item -LiteralPath "$Project/$name" -Force).LinkType) { throw "Unexpected link: $name" }
    }
    if ($Target -in 'android','ios','web') {
        $postDigest=$null
        $null=& "$PSScriptRoot/read-post-settings.ps1" -Project $Project -Digest ([ref]$postDigest)
    }
    $identity = & "$PSScriptRoot/player-identity.ps1" -Project $Project
    $meta = Get-Content -LiteralPath "$Project/blackengine.project.json" -Raw | ConvertFrom-Json -AsHashtable -DateKind String
    if ($meta.format -cne 'blackengine.project/1' -or $meta.graph -cne 'assets/game.graph.json') { throw 'Invalid BlackEngine project' }
    if (!$meta.Contains('gameplay') -or $meta.gameplay -cnotin @('src/gameplay.wang','src/GamePlay.wang')) { throw 'Invalid gameplay entry' }
    $hud = ''
    if ($meta.Contains('hud')) {
        if ($meta.hud -isnot [string] -or $meta.hud -cne 'player-position') { throw 'Invalid project HUD (expected player-position)' }
        $hud = $meta.hud
    }
    if (![IO.Path]::Exists("$Project/$($meta.gameplay)")) { throw "Missing $($meta.gameplay)" }
    $settings = & "$PSScriptRoot/read-game-settings.ps1" -Project $Project
    $gamepadMap = & "$PSScriptRoot/gamepad-map.ps1" -Project $Project
    $padFingerprint = (& "$PSScriptRoot/gamepad-map.ps1" -Map $gamepadMap) -join ','
    if($Target -eq 'macos'){
        $defaultGamepad=& "$PSScriptRoot/gamepad-map.ps1"
        if($padFingerprint -cne ((& "$PSScriptRoot/gamepad-map.ps1" -Map $defaultGamepad) -join ',')){
            throw 'macOS Metal Player currently supports keyboard input only; restore the default gamepad bindings.'
        }
    }
    if (![string]::Equals($settings.title,$identity.title,[StringComparison]::Ordinal)) { throw 'Project title changed while reading settings' }
    $androidIdentity = @{Package=$identity.applicationId;Label=$identity.title;VersionCode=$identity.build;VersionName=$identity.version}
    $sprites = $meta.template -ceq 'demo2d'
    if ($Msaa4 -and $sprites) { throw 'Msaa4 supports 3D projects only' }
    if ($WideEmbeddedPng -and $sprites) { throw 'WideEmbeddedPng supports 3D projects only' }
    if ($hud -and $sprites) { throw 'The player-position HUD requires a 3D gameplay project' }
    $keyboardMap = & "$PSScriptRoot/keyboard-map.ps1" -Project $Project -Sprites:$sprites
    $keyboardFingerprint = $keyboardMap -join ','
    if ($comparison) {
        $pair=& "$PSScriptRoot/android/preview/read-pair.ps1" -Project $Project -CompareProject $CompareProject
        $otherPost=$null
        $null=& "$PSScriptRoot/read-post-settings.ps1" -Project $CompareProject -Digest ([ref]$otherPost)
        if ($postDigest -cne $otherPost) { throw 'Android comparison requires matching assets/post.json files' }
        $otherKeys = & "$PSScriptRoot/keyboard-map.ps1" -Project $CompareProject -Sprites:$sprites
        if ($keyboardFingerprint -cne ($otherKeys -join ',')) {
            throw 'Android comparison requires matching keyboard bindings'
        }
        $otherMap = & "$PSScriptRoot/gamepad-map.ps1" -Project $CompareProject
        if ($padFingerprint -cne ((& "$PSScriptRoot/gamepad-map.ps1" -Map $otherMap) -join ',')) {
            throw 'Android comparison requires matching gamepad bindings'
        }
        if ($pair.applicationId -cne $identity.applicationId -or $pair.template -cne $meta.template -or $identity.applicationId -ceq $previewId) {
            throw 'Invalid Android comparison project identity'
        }
        $androidIdentity.Package=$previewId
        $androidIdentity.Label='BlackEngine A/B Preview'
    }
    if (!$PSBoundParameters.ContainsKey('Width')) { $Width = $settings.width }
    if (!$PSBoundParameters.ContainsKey('Height')) { $Height = $settings.height }
    if (!$IconSvg) { $IconSvg = "$Project/assets/icon.svg" }
    $Graph = "$Project/assets/game.graph.json"
    if (!$AssetGroup -and $settings.palette -eq 1) { $AssetGroup = 'night' }
}
if ($Device) {
    if ($PSBoundParameters.ContainsKey('Width') -or $PSBoundParameters.ContainsKey('Height')) { throw 'Use -Device or custom dimensions, not both' }
    $catalog = Get-Content -LiteralPath "$root/templates/devices.json" -Raw | ConvertFrom-Json
    $selected = @($catalog.devices | Where-Object id -CEQ $Device)
    if ($catalog.format -cne 'be.devices/1' -or $selected.Count -ne 1) { throw "Unknown device: $Device" }
    $Width = $selected[0].height
    $Height = $selected[0].width
}
if ($Portrait -and $Width -gt $Height) { $Width,$Height=$Height,$Width }
if ($AssetGroup -and ((!$Bundle -and !$Graph) -or $AssetGroup -cnotmatch '\A[a-z][a-z0-9_-]{0,31}\z')) {
    throw 'AssetGroup requires -Graph or -Bundle and a valid package ID. Windows updates select it with update-bundle.ps1.'
}
if ($Bundle -and ($Target -eq 'windows' -or !$UpdateUrl -or !$PublicKey)) {
    throw 'Bundle builds require an update URL and public key on Android, iOS or Web. Windows uses the installed update-bundle.ps1.'
}
if (($Keystore -or $KeyAlias) -and $Target -ne 'android') { throw 'Keystore is Android-only' }
if ($VerifyInstall -and $Target -notin 'windows','android') { throw 'VerifyInstall requires windows or android' }
if ($Target -eq 'windows' -and ($UpdateUrl -or $PublicKey)) { throw 'Use installed update-player.ps1 with an explicit trusted key on Windows' }
if ($Graph) {
    foreach ($arg in 'Scene','Texture','Audio') {
        if ($PSBoundParameters.ContainsKey($arg)) { throw "Graph cannot be combined with $arg" }
    }
    $plan=& "$PSScriptRoot/cook-graph.ps1" -Graph $Graph -Project $Project -AssetGroup $AssetGroup -Platform $Target -Cache "$cacheRoot/graph-cache" -WideEmbeddedPng:$WideEmbeddedPng @audit
    "Assets: cooked=$($plan.Cooked -join ',') reused=$($plan.Reused -join ',')"
    if($audit.Count -and $plan.Audit.replaced -ne $plan.Audit.declared){
        throw 'Player requires a graph-only audit selection. Use audit stage separately for custom file sets.'
    }
    $Scene = $plan.Selected.scene
    $Texture = $plan.Selected.texture
    $Audio = $plan.Selected['audio']
}
$modelInputs = @()
$doc = & "$PSScriptRoot/read-scene.ps1" -Scene $Scene -Dependencies ([ref]$modelInputs)
$geometry = @($doc.nodes.Where({ $_.activeInHierarchy -and $_.mesh -cne 'empty' }))
if (!$geometry.Count) { throw 'Scene requires at least one renderable node' }
$graphRgb = ''
if ($Graph) {
    $graphRgb = $plan.Selected.rgb
    foreach ($node in $geometry) {
        if ($node.tint) { $node.color = [Convert]::ToInt32($plan.Selected.rgb,16) }
    }
}
if (!$OutDir) {
    $OutDir = if ($identity) { "$root/dist/projects/$($identity.applicationId)/$Target" }
        elseif ($Target -eq 'android') { "$root/dist" } else { "$root/dist/$Target" }
}
$dest = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutDir)
$stage = [IO.Directory]::CreateTempSubdirectory('be-profile-').FullName
# Typed constants, not user-provided source. Keep names in the authoring file only.
function Number($value) {
    $v = ([double]$value).ToString('R', [Globalization.CultureInfo]::InvariantCulture)
    if ($v -notmatch '[.eE]') { return "$v.0" }
    return $v
}
function Vec($v) { return "m.V3($(Number $v[0]), $(Number $v[1]), $(Number $v[2]))" }
function Scene-Module {
    'import "core/Bmath.wang" as m;'
    'import "core/Scene.wang" as scene;'
    '@Version("1")'
    'pub fn BuildBehavior() -> List<float64> {'
    '    const words: List<float64> = List.New();'
    if ($doc.Contains('behavior')) {
        foreach ($word in $doc.behavior) { "    words.Push($(Number $word));" }
    }
    '    return words;'
    '}'
    'pub fn BuildCamera() -> scene.Camera {'
    '    const cam = scene.CameraDefault();'
    "    cam.position = $(Vec $doc.camera.eye);"
    "    cam.target = $(Vec $doc.camera.target);"
    "    cam.fov_deg = $(Number $doc.camera.fov);"
    '    return cam;'
    '}'
    'pub fn BuildScene() -> scene.Scene {'
    '    const sc = scene.SceneNew();'
    '    const sun = sc.light;'
    "    sun.dir = m.V3Norm($(Vec $doc.sun.direction));"
    "    sun.intensity = $(Number $doc.sun.intensity);"
    '    sun.casts_shadow = false;'
    "    sc.ambient = $(Number $doc.sun.ambient);"
    for ($i = 0; $i -lt $doc.nodes.Count; $i += 32) { "    batch_$i(sc);" }
    '    return sc;'
    '}'
    for ($i = 0; $i -lt $doc.nodes.Count; $i++) {
        if ($i%32 -eq 0) { "fn batch_$i(sc: scene.Scene) {" }
        $node = $doc.nodes[$i]
        $mesh = switch -CaseSensitive ($node.mesh) {
            'plane' { 'scene.MeshPlane(1)' }
            'cube' { 'scene.MeshCube()' }
            'pyramid' { 'scene.MeshPyramid()' }
            default { throw 'Unknown primitive' }
        }
        '    const e{0} = scene.EntityNew({1}, "node-{1}", {2}, scene.MatSolid({3}));' -f $i,$node.id,$mesh,$node.color
        "    e$i.detail_layer = $($node.layer);"
        if ($node.Contains('actor')) { "    e$i.actor = $($node.actor);" }
        "    e$i.spin = $($node.spin.ToString().ToLowerInvariant());"
        "    e$i.tint = $($node.tint.ToString().ToLowerInvariant());"
        "    const t$i = e$i.transform;"
        "    t$i.position = $(Vec $node.position);"
        "    t$i.scale = $(Vec $node.scale);"
        if ($node.Contains('pitch') -or $node.Contains('yaw') -or $node.Contains('roll')) {
            "    t$i.rotation = m.V3($(Number $node['pitch']), $(Number $node['yaw']), $(Number $node['roll']));"
        }
        "    scene.SceneAdd(sc, e$i);"
        if ($i%32 -eq 31 -or $i+1 -eq $doc.nodes.Count) { '}' }
    }
}
try {
    $asset = @{Width=$Width; Height=$Height}
    if ($AdaptiveDisplay) { $asset.AdaptiveDisplay=$true }
    if ($Msaa4) { $asset.Msaa4=$true }
    if ($WideEmbeddedPng) { $asset.WideEmbeddedPng=$true }
    if ($hud -and $Target -in 'windows','android','web') { $asset.Hud=$hud }
    if ($PreviewOnly -and !$comparison) { $asset.PreviewOnly=$true }
    if ($IconSvg) {
        if ((Get-BeSha256File $IconSvg) -ceq (Get-BeSha256File "$root/assets/branding/app.svg")) {
            $asset.IconDir="$root/assets/branding/default"
        } else {
            $asset.IconDir=& "$PSScriptRoot/icon.ps1" -Svg $IconSvg -CacheRoot "$cacheRoot/icon-cache"
        }
    }
    "Display: ${Width}x${Height} (design pixels; native drawable follows the window)"
    if ($Audio) {
        if($Graph){$asset.BaseAudio=$plan.Assets[$plan.Slots[$plan.Group].audio].Path}
        else{
            $asset.BaseAudio = "$stage/default.beaudio"
            & "$PSScriptRoot/cook-audio.ps1" -Audio $Audio -OutFile $asset.BaseAudio
        }
    }
    $layers = 1
    if ($Texture) {
        $cooked=if($Graph){$plan.TextureCook}else{& "$PSScriptRoot/cook-texture.ps1" -Texture $Texture -Platform $Target -PassThru -CacheOnly -WideEmbeddedPng:$WideEmbeddedPng}
        $asset.BaseTexture=$cooked.path
        "Texture: $($cooked.format) cacheHit=$($cooked.cacheHit) decoded=$($cooked.decoded) encoded=$($cooked.encoded) bytes=$($cooked.bytes)"
        & "$PSScriptRoot/update-player.ps1" -Texture -EmbeddedPlatform $Target -Sprites:$sprites -ValidatePayload ([IO.File]::ReadAllBytes($asset.BaseTexture)) -LayerCount ([ref]$layers) -WideEmbeddedPng:$WideEmbeddedPng
        # Windows verification also exercises signed, portable BTX1 updates.
        if($Target -eq 'windows' -and $sprites -and $cooked.format -eq 'bc7'){
            $asset.ProbeAtlas=(& "$PSScriptRoot/cook-texture.ps1" -Texture $Texture -Cache "$cacheRoot/graph-cache/textures" -PassThru -CacheOnly).path
        }
    }
    foreach ($node in $geometry) {
        if ($node.layer -gt $layers) { throw "Missing texture layer $($node.layer) for node $($node.id)" }
        if ($node.layer -gt 1 -and !$Bundle -and ($UpdateUrl -or $PublicKey)) {
            throw 'Multi-layer scene requires a BE4 bundle for updates'
        }
    }
    Copy-Item -LiteralPath "$root/wang.toml" -Destination $stage
    Copy-BePlayerSources "$root/src" "$stage/src"
    # Route filtered rows and any ancestry through the same BE2 cooker.
    # The primitive constant emitter expects a flat, all-renderable list.
    if ($Target -in 'windows','macos','linux' -or $modelInputs.Count -or $Project -or $geometry.Count -ne $doc.nodes.Count -or $doc.nodes.Where({ $null -ne $_['parent'] },'First').Count) {
        if($Graph){$asset.BaseScene=$plan.Assets[$plan.Slots[$plan.Group].scene].Path}
        else{
            $asset.BaseScene = "$stage/default.bemesh"
            & "$PSScriptRoot/cook-scene.ps1" -Scene $Scene -OutFile $asset.BaseScene
        }
        # The active variant remains base; do not duplicate the default payload.
        # Metal consumes one startup mesh. BaseScene is already the selected
        # group's cooked mesh, so no second main-scene fallback is needed.
        if ($Project -and $Target -ne 'macos' -and ($Scene -cne $plan.MainScene -or $graphRgb -cne $plan.MainTint)) {
            $asset.MainScene=$plan.MainCooked
        }
    } else {
        Scene-Module | Set-Content -LiteralPath "$stage/src/PlayerScene.wang" -Encoding utf8NoBOM
    }
    $entry = "$stage/src/PlayerGeometry.wang"
    if ($Target -eq 'web' -and !$Project) {
        [IO.Directory]::CreateDirectory("$stage/web") | Out-Null
        Copy-Item -LiteralPath "$root/web/Player.wang" -Destination "$stage/web"
        $entry = "$stage/web/Player.wang"
    }
    if ($Target -eq 'windows') { $entry = "$stage/src/WindowsPlayer.wang" }
    if ($Target -eq 'macos') {
        Copy-Item -LiteralPath "$PSScriptRoot/apple/MacMetalPlayer.wang" -Destination "$stage/src/MacMetalPlayer.wang"
        Copy-Item -LiteralPath "$PSScriptRoot/apple/WangEmbedHost.wang" -Destination "$stage/src/WangEmbedHost.wang"
        $entry = "$stage/src/MacMetalPlayer.wang"
    }
    if ($Project) {
        if ($WatchCode) { $before = & "$PSScriptRoot/reload-schema.ps1" -Source "$Project/src" -PackageRoot $Project }
        if ($WatchCode -or $comparison) {
            # Development source reloading and dual-project comparisons keep
            # all runtime sources and never publish a WBC receipt.
            & "$PSScriptRoot/stage-game.ps1" -Project $Project -Stage $stage -Entry $entry -Speed $settings.speed -Development
        } else {
            $moduleDir=Join-Path $stage 'gameplay-modules'
            $gameplayPlatform=$Target
            $receipt=& "$PSScriptRoot/build-wanglib.ps1" -Source $Project -Action Build -Out $moduleDir -Platform $gameplayPlatform -StripLevel $StripLevel -PlayerEntry $entry -PlayerScene $Scene -Speed $settings.speed -Development:($Development -or $PreviewOnly) | ConvertFrom-Json -DateKind String
            if ($receipt.applicationId -cne $identity.applicationId -or $receipt.version -cne $identity.version -or
                $receipt.build -ne $identity.build) { throw 'Player identity changed during WBC staging' }
            if (!$receipt.wbcComplete) { Write-Warning "WBC update blocked: $($receipt.blocked)" }
            $asset.ModuleDirectory=$moduleDir
        }
        if ($comparison) {
            # Compile B as a second gameplay-only module. A owns the GPU, assets,
            # particle emitter, input history and project settings for both sides.
            $alt="$stage/comparison"
            [void][IO.Directory]::CreateDirectory("$alt/src")
            Copy-Item -LiteralPath "$root/wang.toml" -Destination $alt
            $other="$alt/src/PlayerGeometry.wang"
            [IO.File]::WriteAllText($other,'@Version("1")'+[char]10+'fn main() {}'+[char]10)
            & "$PSScriptRoot/stage-game.ps1" -Project $CompareProject -Stage $alt -Entry $other -Speed $settings.speed -GameplayOnly
            $asset.CompareProject=$CompareProject
            $asset.ComparisonEntry=$other
            $asset.ComparisonSources=$pair
        }
        if ($WatchCode) {
            $snapshot = & "$PSScriptRoot/reload-schema.ps1" -Source "$stage/src/project" -PackageRoot $stage
            if ($snapshot.Digest -cne $before.Digest -or $snapshot.Schema -cne $before.Schema) { throw 'Gameplay changed during staging' }
            $asset.HotSchema = $snapshot.Schema
            if ($EditorPlay) { $asset.EditorPlay=$true }
        }
        foreach ($sourceProject in @($Project,$CompareProject)) {
            if (!$sourceProject) { continue }
            $currentKeys = & "$PSScriptRoot/keyboard-map.ps1" -Project $sourceProject -Sprites:$sprites
            if ($keyboardFingerprint -cne ($currentKeys -join ',')) {
                throw 'Keyboard bindings changed during staging'
            }
            $currentMap = & "$PSScriptRoot/gamepad-map.ps1" -Project $sourceProject
            if ($padFingerprint -cne ((& "$PSScriptRoot/gamepad-map.ps1" -Map $currentMap) -join ',')) {
                throw 'Gamepad bindings changed during staging'
            }
        }
        $asset.Game = $true
        if ($Target -in 'android','windows','linux','web') { $asset.KeyboardMap = $keyboardMap }
        if ($null -ne $gamepadMap) { $asset.GamepadMap = $gamepadMap }
        if ($sprites) { $asset.Sprites = $true }
        if ($Project) { $asset.Project = $Project }
        if ($Target -in 'android','ios','web') { $asset.PostDigest = [string]$postDigest }
        if ($Target -ne 'android') { $asset.Identity = $identity }
    }
    [void][IO.Directory]::CreateDirectory($OutDir)
    # Diagnostics belong to the build process, never to the player's allowlisted output.
    # macOS stages its pinned Metal host and display constants in pack-macos.
    if ($Target -ne 'macos') {
        Invoke-BeProcess (Get-Wang) @('check',$entry,'--strip-editor') 120 -SlotWaitSeconds 30 | ForEach-Object { Write-Verbose $_ }
    }
    $feed = @{ UpdateUrl=$UpdateUrl; PublicKey=$PublicKey }
    if ($Bundle) { $feed.Bundle = $true }
    # A local palette chooses embedded content only, not the remote selector.
    if ($Bundle -and $pinnedGroup) { $feed.AssetGroup = $pinnedGroup }
    switch ($Target) {
        'windows' {
            if ($Project) { & "$PSScriptRoot/platform-modules.ps1" -Action Activate -Project $Project -Platform windows | Out-Null }
            & $graphics.Entry -Entry $entry -OutDir $dest -VerifyInstall:$VerifyInstall -Scene $Scene -GraphRgb $graphRgb -GraphicsBackend $graphics.Id @asset @signedCodeOptions @presentationOptions
            if ($WatchCode) {
                $sessionInfo=[ordered]@{schema=$snapshot.Schema;digest=$snapshot.Digest;applicationId=$identity.applicationId
                    sprites=$sprites;speed=$settings.speed;gamepad=$padFingerprint;keyboard=$keyboardFingerprint}
                if ($EditorPlay) { $sessionInfo.editorPlay=$true }
                $sessionInfo | ConvertTo-Json -Compress |
                    Set-Content -LiteralPath "$dest/source.json" -NoNewline -Encoding utf8NoBOM
            }
        }
        'linux' {
            $fit=!$PSBoundParameters.ContainsKey('Width') -and !$PSBoundParameters.ContainsKey('Height')
            & "$PSScriptRoot/linux/build.ps1" -OutDir $dest -FollowDisplay:$fit @asset @signedCodeOptions @presentationOptions
        }
        'macos' {
            if (!$Project -or !$asset.ContainsKey('ModuleDirectory') -or !$asset.ContainsKey('BaseScene')) {
                throw 'macOS Metal Player requires a staged project, scene and WBC module set'
            }
            $macOptions=@{Entry=$entry;OutDir=$dest;BaseScene=$asset.BaseScene;ModuleDirectory=$asset.ModuleDirectory
                Project=$Project;Identity=$identity;Width=$Width;Height=$Height;Game=$true
                KeyboardMap=$keyboardMap;GamepadMap=$gamepadMap
                FollowDisplay=(!$PSBoundParameters.ContainsKey('Width') -and !$PSBoundParameters.ContainsKey('Height'))}
            foreach($key in 'BaseTexture','BaseAudio','MainScene'){
                if($asset.ContainsKey($key)){$macOptions[$key]=$asset[$key]}
            }
            & "$PSScriptRoot/apple/pack-macos.ps1" @macOptions @presentationOptions @signedCodeOptions
        }
        'android' {
            if (!$Project -or !$asset.ContainsKey('ModuleDirectory') -or !$asset.ContainsKey('BaseScene')) {
                throw 'Android native rendering requires a staged project, scene and WBC module set'
            }
            & "$PSScriptRoot/platform-modules.ps1" -Action Activate -Project $Project -Platform android | Out-Null
            $androidOptions=@{}
            if ($AppBundle) { $androidOptions.AppBundle=$true }
            if ($Bundletool) { $androidOptions.Bundletool=$Bundletool }
            if ($Keystore) { $androidOptions.Keystore=$Keystore }
            if ($KeyAlias) { $androidOptions.KeyAlias=$KeyAlias }
            & "$PSScriptRoot/pack-apk.wang.ps1" -Entry $entry -OutDir $dest -Package $identity.applicationId -Label $identity.title -VersionCode $identity.build -VersionName $identity.version -Width $Width -Height $Height @feed @asset @androidOptions @presentationOptions @signedCodeOptions
            if ($VerifyInstall) {
                $mayBeStill = $true -notin $geometry.spin
                if ($doc.Contains('behavior')) {
                    $words = $doc.behavior
                    for ($i = 3; $i -lt 99; $i += 8) {
                        if ($words[$i] -eq $words[2]) {
                            $mayBeStill = $mayBeStill -or $words[$i+5] -eq 0
                            break
                        }
                    }
                }
                $androidHost = & "$PSScriptRoot/android/resolve-host.ps1" -Root $root | ConvertFrom-Json -AsHashtable
                if ($androidHost.provider -eq 'mumu') {
                    & "$PSScriptRoot/android/verify-mumu.ps1" -Apk "$dest/blackengine-game.apk" -Manager $androidHost.manager -Instance $androidHost.instance -Adb $androidHost.adb -AllowStatic:$mayBeStill -Game -Sprites:$sprites -Package $identity.applicationId -Label $identity.title -VersionName $identity.version -VersionCode $identity.build -KeyboardMap $keyboardMap -EvidenceDir (Join-Path $dest 'verification')
                } elseif ($androidHost.host -eq 'macos') {
                    & "$PSScriptRoot/android/verify-bluestacks.ps1" -Apk "$dest/blackengine-game.apk" -AllowStatic:$mayBeStill -Game -Sprites:$sprites -Sdk $androidHost.sdk -Adb $androidHost.adb -DeviceSerial $androidHost.serial -Package $identity.applicationId -Label $identity.title -VersionCode $identity.build -VersionName $identity.version -KeyboardMap $keyboardMap -OutDir (Join-Path $dest 'verification')
                } else {
                    & "$PSScriptRoot/android/verify-native.ps1" -Apk "$dest/blackengine-game.apk" -Package $identity.applicationId -Adb $androidHost.adb -Serial $androidHost.serial -Sdk $androidHost.sdk -Label $identity.title -VersionCode $identity.build -VersionName $identity.version -AllowStatic:$mayBeStill -OutDir (Join-Path $dest 'verification')
                }
            }
        }
        'web' {
            if ($Project) { & "$PSScriptRoot/platform-modules.ps1" -Action Activate -Project $Project -Platform web | Out-Null }
            & "$PSScriptRoot/pack-web.ps1" -Entry $entry -OutDir $dest -GraphicsBackend $GraphicsBackend @feed @asset @presentationOptions
        }
        'ios' { & "$PSScriptRoot/pack-ios.ps1" -Entry $entry -OutFile "$dest/BlackEngine-iOS.zip" @feed @asset @presentationOptions }
    }
} finally {
    $item = Get-Item -LiteralPath $stage
    if ($item.Parent.FullName -eq [IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetTempPath()) -and
        $item.Name.StartsWith('be-profile-') -and !$item.LinkType) {
        Remove-Item -LiteralPath $item.FullName -Recurse -Force
    }
}
