#requires -Version 7.7
param([string]$Entry, [string]$ModuleDirectory, [string]$Version, [string]$OutDir, [switch]$VerifyInstall,
      [string]$BaseTexture, [string]$ProbeAtlas, [string]$BaseAudio, [string]$Scene, [string]$GraphRgb,
    [ValidateRange(240,8192)][int]$Width=1920,
    [ValidateRange(240,8192)][int]$Height=1080,
    [string]$IconDir="$PSScriptRoot/../../assets/branding/default",
    [string]$BaseScene, [string]$MainScene, [switch]$Game, [string]$Project, [switch]$PreviewOnly, [switch]$Sprites,
    [ValidateSet('', 'player-position')][string]$Hud='',
    [System.Collections.IDictionary]$Identity,[string]$HotSchema,[switch]$EditorPlay,
    [ValidateRange(1000,120000)][int]$FrameCount, [switch]$RecoveryProbe,
    [ValidateRange(0,131071)][int]$MatrixStart, [ValidateRange(1,131072)][int]$MatrixCount,
    [string]$GraphicsBackend='d3d12',
    [int[]]$GamepadMap, [int[]]$KeyboardMap,
    [string]$SignedCodeUrl, [string]$SignedCodePublicKey, [string]$SignedCodeChannel, [long]$SignedCodeMinimumEpoch,
    [string]$PresentationUrl, [string]$PresentationPublicKey, [string]$PresentationChannel,
    [switch]$AdaptiveDisplay,
    [switch]$Msaa4,
    [switch]$StaticTwoTextures)

$ErrorActionPreference = 'Stop'
$GraphicsBackend=(& "$PSScriptRoot/graphics.ps1" -Backend $GraphicsBackend).Id
if ($Msaa4 -and $GraphicsBackend -cne 'd3d12') { throw 'Msaa4 requires the Windows D3D12 backend' }
. "$PSScriptRoot/../player-boundary.ps1"
foreach ($path in $Entry,$Scene,$BaseScene,$MainScene,$BaseTexture,$BaseAudio,$SignedCodePublicKey,$PresentationPublicKey,"$IconDir/app.ico") {
    Assert-BePlayerInput $path
}
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') {
    throw 'The Windows player requires a Windows x64 build host'
}
if ($Game -and (!$BaseScene -or !$Entry)) { throw 'Project gameplay requires a cooked BaseScene and staged Wang Entry' }
if ($AdaptiveDisplay -and (!$Game -or $EditorPlay)) { throw 'AdaptiveDisplay requires a project game outside Editor Play' }
if ($Msaa4 -and (!$Game -or $Sprites -or $EditorPlay)) { throw 'Msaa4 requires a 3D project game outside Editor Play' }
if ($StaticTwoTextures -and (!$Game -or !$Project -or !$PreviewOnly -or !$BaseTexture -or $Sprites -or $EditorPlay -or
    $VerifyInstall -or $Msaa4 -or $AdaptiveDisplay -or $FrameCount -or $MatrixCount -or $MainScene)) {
    throw 'StaticTwoTextures is an experimental plain 3D preview only, with a two-layer BTS1 base texture'
}
if ($Hud -and !$Game) { throw 'Hud requires project gameplay' }
if (!$Game -and $PSBoundParameters.ContainsKey('GamepadMap')) { throw 'GamepadMap requires a Wang game' }
if (!$Game -and $PSBoundParameters.ContainsKey('KeyboardMap')) { throw 'KeyboardMap requires a Wang game' }
if ($Sprites -and (!$Game -or !$BaseTexture)) { throw 'Sprites requires a Wang game and a base atlas' }
$hot=$PSBoundParameters.ContainsKey('HotSchema')
$protected=$PSBoundParameters.ContainsKey('SignedCodeUrl') -or $PSBoundParameters.ContainsKey('SignedCodePublicKey') -or
    $PSBoundParameters.ContainsKey('SignedCodeChannel') -or $PSBoundParameters.ContainsKey('SignedCodeMinimumEpoch')
if ($StaticTwoTextures -and $protected) { throw 'StaticTwoTextures does not support signed-code channels' }
$signedCode=$null
if ($protected) {
    if (!$Game -or !$Project -or $PreviewOnly -or $hot -or !$SignedCodeUrl -or !$SignedCodePublicKey -or
        $SignedCodeChannel -cnotmatch '\A[a-z][a-z0-9_-]{0,31}\z' -or $SignedCodeMinimumEpoch -lt 1) {
        throw 'Signed Windows gameplay requires a formal project, URL, public key, channel and minimum epoch'
    }
    $endpoint=$null
    if($SignedCodeUrl.Length -gt 2048 -or $SignedCodeUrl -cmatch '[\x00-\x20\x7f\\]' -or
       ![uri]::TryCreate($SignedCodeUrl,[UriKind]::Absolute,[ref]$endpoint) -or $endpoint.Scheme -cne 'https' -or
       !$endpoint.Host -or $endpoint.UserInfo -or $endpoint.Query -or $endpoint.Fragment -or $endpoint.AbsoluteUri.Length -gt 2048){
        throw 'Expected a direct HTTPS signed WBC endpoint'
    }
    $file=Get-Item -LiteralPath $SignedCodePublicKey -Force
    if($file.PSIsContainer -or $file.LinkType -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $file.Length -ne 32){
        throw 'Expected a regular 32-byte Ed25519 publisher public key'
    }
    $stream=[IO.File]::Open($file.FullName,'Open','Read','Read')
    try{
        if($stream.Length -ne 32){throw 'Ed25519 publisher key size changed'}
        $key=[byte[]]::new(32)
        $stream.ReadExactly($key,0,32)
    }finally{$stream.Dispose()}
    $signedCode=@{url=$endpoint.AbsoluteUri;key=$key;channel=$SignedCodeChannel;minimumEpoch=$SignedCodeMinimumEpoch}
}
if ($EditorPlay -and (!$hot -or !$PreviewOnly -or !$Game -or !$Project)) {
    throw 'EditorPlay requires a private gameplay preview with HotSchema'
}
if (($MatrixCount -or $PSBoundParameters.ContainsKey('MatrixStart')) -and
    (!$MatrixCount -or $MatrixStart+$MatrixCount -gt 131072 -or !$Game -or !$PreviewOnly -or $Sprites -or
     $VerifyInstall -or $FrameCount -or $RecoveryProbe -or $hot -or $Width -ne 320 -or $Height -ne 240)) {
    throw 'Matrix requires a private 320x240 3D preview and a valid shard'
}
if ($RecoveryProbe -and (!$Game -or !$PreviewOnly -or $VerifyInstall -or $FrameCount -or $hot)) {
    throw 'RecoveryProbe requires a private D3D12 preview game without code watching or benchmarking'
}
if ($FrameCount -and (!$PreviewOnly -or !$Game -or $VerifyInstall -or $hot)) {
    throw 'FrameCount requires a private preview game without code watching'
}
if ($hot) { throw 'Windows Wang Embed Player cannot yet reload project source or serve Editor Play sessions' }
$presentationRequested=$PSBoundParameters.ContainsKey('PresentationUrl') -or
    $PSBoundParameters.ContainsKey('PresentationPublicKey') -or $PSBoundParameters.ContainsKey('PresentationChannel')
if ($StaticTwoTextures -and $presentationRequested) { throw 'StaticTwoTextures does not support presentation channels' }
$presentation=$null
if($presentationRequested){
    if(!$Game -or !$Project -or !$Identity -or $PreviewOnly){
        throw 'Windows presentation requires a formal D3D12 gameplay Player'
    }
    if(!$PresentationUrl -or !$PresentationPublicKey -or $PresentationChannel -cnotmatch '\A[a-z][a-z0-9_-]{0,31}\z'){
        throw 'Presentation requires an HTTPS URL, a pinned P-256 key and a channel'
    }
    $endpoint=$null
    if($PresentationUrl.Length -gt 1024 -or $PresentationUrl -cmatch '[\x00-\x20\x7f\\]' -or
       ![uri]::TryCreate($PresentationUrl,[UriKind]::Absolute,[ref]$endpoint) -or $endpoint.Scheme -cne 'https' -or
       !$endpoint.Host -or $endpoint.UserInfo -or $endpoint.Query -or $endpoint.Fragment){
        throw 'Expected an HTTPS presentation channel directory'
    }
    $publisher=Get-Item -LiteralPath $PresentationPublicKey -Force
    if($publisher.PSIsContainer -or $publisher.LinkType -or ($publisher.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
       $publisher.Length -ne 91){throw 'Presentation requires a regular canonical P-256 SPKI key'}
    $key=[IO.File]::ReadAllBytes($publisher.FullName)
    if($key.Length -ne 91 -or ![Convert]::ToHexStringLower($key).StartsWith('3059301306072a8648ce3d020106082a8648ce3d03010703420004')){
        throw 'Presentation key must be uncompressed P-256 SPKI'
    }
    $public=[Security.Cryptography.ECDsa]::Create()
    try{
        $used=0
        $public.ImportSubjectPublicKeyInfo($key,[ref]$used)
        if($used -ne $key.Length -or $public.ExportParameters($false).Curve.Oid.Value -cne '1.2.840.10045.3.1.7'){
            throw 'Invalid P-256 publisher key'
        }
    }finally{$public.Dispose()}
    $presentation=[ordered]@{url=$endpoint.AbsoluteUri.TrimEnd('/');applicationId=$Identity.applicationId
        channel=$PresentationChannel;key=$key}
}
if ($Game -and !$ModuleDirectory) { throw 'Windows Wang Embed gameplay requires a verified module directory from tools/player.ps1' }
if (!$PSBoundParameters.ContainsKey('BaseScene')) { throw 'Windows Wang Embed Player requires a cooked BE2 scene from tools/player.ps1' }
$root = (Get-Item "$PSScriptRoot/../..").FullName
. "$PSScriptRoot/identity.ps1"
$postVolume=$null
$postDigest=$null
if ($Game) {
    if ([IO.File]::Exists("$Project/src/Duo.wang")) {
        throw 'Windows Wang Embed Player cannot yet run the project Duo entry'
    }
    $fx=& "$root/tools/read-particle-settings.ps1" -Project $Project -Sprites:$Sprites
    if ($fx -and $fx.enabled) { throw 'Windows Wang Embed Player cannot yet render project particles' }
    $postVolume=& "$root/tools/read-post-settings.ps1" -Project $Project -Digest ([ref]$postDigest)
}
$postEnabled=$null -ne $postVolume -and $postVolume.enabled
if ($Msaa4 -and ($postEnabled -or $presentationRequested)) { throw 'Msaa4 does not yet support post processing or presentation' }
if ($StaticTwoTextures -and $postEnabled) { throw 'StaticTwoTextures does not support post processing' }
if ($Game -or $Project -or $PSBoundParameters.ContainsKey('Identity')) {
    if (!$Game -or !$Project -or !$Identity -or $Version) { throw 'Project games require an identity, not a separate MSI version' }
    $layout=Get-PlayerLayout $Identity
    $current=& "$root/tools/player-identity.ps1" -Project $Project
    if ($current.applicationId -cne $layout.Id -or $current.version -cne $layout.Version -or
        $current.build -ne $layout.Build -or $current.title -cne $layout.Title) {
        throw 'Project identity changed during staging'
    }
    if ($protected) { $signedCode.applicationId=$layout.Id }
    # Direct native builds (e.g. frame budgets) do not go through player.ps1.
    # Use the same canonical project map and reject stale explicit snapshots.
    $padLoader="$root/tools/gamepad-map.ps1"
    $projectMap=& $padLoader -Project $Project
    $bindings=& $padLoader -Map $projectMap
    if ($PSBoundParameters.ContainsKey('GamepadMap')) {
        $stagedMap=& $padLoader -Map $GamepadMap
        if (($stagedMap -join ',') -cne ($bindings -join ',')) { throw 'Project gamepad bindings changed during staging' }
    }
    $keyLoader="$root/tools/keyboard-map.ps1"
    $keys=& $keyLoader -Project $Project -Sprites:$Sprites
    if ($PSBoundParameters.ContainsKey('KeyboardMap')) {
        $stagedKeys=& $keyLoader -Map $KeyboardMap -Sprites:$Sprites
        if (($stagedKeys -join ',') -cne ($keys -join ',')) { throw 'Project keyboard bindings changed during staging' }
    }
    $Version=$layout.Version
    if (!$OutDir -and !$PreviewOnly) { $OutDir="$root/dist/projects/$($layout.Id)/windows" }
} else { $layout=Get-PlayerLayout $null }
if ($PreviewOnly) {
    if (!$OutDir -or $VerifyInstall) { throw 'PreviewOnly requires a session directory, never installation' }
    $relative = [IO.Path]::GetRelativePath($root,[IO.Path]::GetFullPath($OutDir)).Replace('\','/')
    if ($relative -cnotmatch '^build/(graph-preview|preview)/[a-f0-9]{32}/native$' -or [IO.Path]::Exists($OutDir)) {
        throw 'PreviewOnly requires a fresh preview session'
    }
}
. "$root/tools/wang.ps1"
$wang = Get-Wang
$compilerHash=Get-BeSha256File $wang
if ($protected) { $null=& "$PSScriptRoot/build-embed.ps1" -Action Plan -PublisherArchives -WangExe $wang }
if (-not $Version) {
    $Version = [regex]::Match((Get-Content "$root/wang.toml" -Raw), '(?m)^version\s*=\s*"([^"]+)"').Groups[1].Value
}
if ($Version -notmatch '^\d{1,3}\.\d{1,3}\.\d{1,5}$' -or
    ([version]$Version).Major -gt 255 -or ([version]$Version).Minor -gt 255 -or
    ([version]$Version).Build -gt 65535) { throw "Invalid MSI version: $Version" }
if (-not $OutDir) { $OutDir = if ($Sprites) { "$root/dist/sprites/windows" } else { "$root/dist/windows" } }
$OutDir = [IO.Directory]::CreateDirectory($OutDir).FullName
$wix = if ($PreviewOnly) { $null }
       elseif ($env:WIX_EXE) { $env:WIX_EXE }
       elseif (Test-Path "$root/build/wix5/wix.exe") { "$root/build/wix5/wix.exe" }
       else { (Get-Command wix -CommandType Application).Source }

. "$PSScriptRoot/msvc.ps1"

$temp = [IO.Directory]::CreateTempSubdirectory('be-win-').FullName
try {
    $resources = @("/DBE_WIDTH=$Width","/DBE_HEIGHT=$Height")
    if ($AdaptiveDisplay) { $resources += '/DBE_ADAPTIVE_DISPLAY=1' }
    if ($Msaa4) { $resources += '/DBE_MSAA4=1' }
    if ($StaticTwoTextures) { $resources += '/DBE_STATIC_TWO_TEXTURES=1' }
    Copy-Item -LiteralPath "$IconDir/app.ico" -Destination "$temp/app.ico"
    Copy-Item -LiteralPath "$PSScriptRoot/BlackEngine.manifest" -Destination "$temp/BlackEngine.manifest"
    $rcLines = @('1 24 "BlackEngine.manifest"','101 ICON "app.ico"')
    if ($ModuleDirectory) {
        if (!$Game -or !$Identity) { throw 'Module inventory requires a project player' }
        $set=Read-BePlayerModules $ModuleDirectory 'windows' $Identity.applicationId $Identity.version $Identity.build
        $expectedModules=$set.Manifest
        if (!$expectedModules.wbcComplete) { throw 'Windows Wang Embed Player requires complete gameplay bytecode' }
        foreach ($name in $set.Files.Keys) { [IO.File]::WriteAllBytes("$temp/$name",$set.Files[$name]) }
        $rcLines+='311 RCDATA "modules.json"','312 RCDATA "gameplay.pack.json"','313 RCDATA "gameplay.wanglib"'
    }
    if ($BaseTexture) {
        # RCDATA keeps the exact BE3 bytes inside the PE. No separate file
        # to locate, install or accidentally leave behind on a downgrade.
        $inputTexture = Get-Item -LiteralPath $BaseTexture
        $maxTexture=if($StaticTwoTextures){50331680}else{16777228}
        if ($inputTexture.Length -gt $maxTexture) { throw 'Oversize base texture' }
        Copy-Item -LiteralPath $inputTexture.FullName -Destination "$temp/base.betex"
        $textureBytes=[IO.File]::ReadAllBytes("$temp/base.betex")
        if ($StaticTwoTextures) {
            . "$PSScriptRoot/static-two-texture.ps1"
            $textureDepth=Get-BeStaticTwoTextureDepth $textureBytes
        } else {
            & "$root/tools/update-player.ps1" -Texture -EmbeddedPlatform windows -Sprites:$Sprites -ValidatePayload $textureBytes
        }
        $rcLines += '301 RCDATA "base.betex"'
        $resources += '/DBE_HAS_BASE_TEXTURE'
    }
    if ($BaseAudio) {
        $inputAudio = Get-Item -LiteralPath $BaseAudio
        if ($inputAudio.Length -gt 6291456) { throw 'Oversize base sound bank' }
        Copy-Item -LiteralPath $inputAudio.FullName -Destination "$temp/base.beaudio"
        & "$root/tools/update-player.ps1" -Audio -ValidatePayload ([IO.File]::ReadAllBytes("$temp/base.beaudio"))
        $rcLines += '302 RCDATA "base.beaudio"'
        $resources += '/DBE_HAS_BASE_AUDIO'
    }
    if ($PSBoundParameters.ContainsKey('BaseScene')) {
        if ([string]::IsNullOrWhiteSpace($BaseScene)) { throw 'Empty BaseScene' }
        # Capture once under a read lock. Validate, hash, verify and pack
        # the same snapshot even if the external cooker replaces its output.
        $stream = [IO.File]::OpenRead((Get-Item -LiteralPath $BaseScene).FullName)
        try {
            if ($stream.Length -lt 216 -or $stream.Length -gt 138674680) {
                throw 'Invalid base BE2 size'
            }
            $bytes = [byte[]]::new($stream.Length)
            $stream.ReadExactly($bytes,0,$bytes.Length)
        } finally { $stream.Dispose() }
        if ($StaticTwoTextures) {
            $required=0
            & "$root/tools/update-player.ps1" -Scene -EmbeddedPlatform windows -ValidatePayload $bytes -LayerCount ([ref]$required)
            if ($required -gt $textureDepth) { throw 'Insufficient static texture layers for scene' }
        } else {
            $pair = if ($BaseTexture) { @{PairedTexture=[IO.File]::ReadAllBytes("$temp/base.betex")} }
                    else { @{Independent=$true} }
            & "$root/tools/update-player.ps1" -Scene -EmbeddedPlatform windows -ValidatePayload $bytes @pair
        }
        $BaseScene = "$temp/base.bemesh"
        [IO.File]::WriteAllBytes($BaseScene,$bytes)
        $digest = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))
        $rcLines += '303 RCDATA "base.bemesh"'
    }
    if ($PSBoundParameters.ContainsKey('MainScene')) {
        $mainData=& "$root/tools/read-main-mesh.ps1" -BaseScene $BaseScene -MainScene $MainScene
        [IO.File]::WriteAllBytes("$temp/main.bemesh",$mainData)
        $rcLines += '304 RCDATA "main.bemesh"'
    }
    $embed=& "$PSScriptRoot/build-embed.ps1" -Action Ensure -PublisherArchives:$protected -WangExe $wang
    if ($embed.compilerSha256 -cne $compilerHash -or (Get-BeSha256File $wang) -cne $compilerHash) {
        throw 'Wang Release compiler changed during Windows Player staging'
    }
    $runtime=Join-Path $temp 'windows-player.wanglib'
    Invoke-BeProcess $wang @('build-lib',"$root/src/WindowsPlayer.wang",'-o',$runtime,'--target','server','--strip-editor') 180 -SlotWaitSeconds 20 |
        ForEach-Object { Write-Verbose $_ }
    if ((Get-BeSha256File $wang) -cne $compilerHash) { throw 'Wang Release compiler changed during WBC compilation' }
    $rcLines += '314 RCDATA "windows-player.wanglib"'
    $hostUnit=Join-Path $temp 'windows-player.cpp'
    $logger=& "$root/tools/read-logger-settings.ps1" -Project $Project
    & "$PSScriptRoot/emit-embed.ps1" -Unit $hostUnit -DebugConsole:$logger.DebugConsole -LogMask $logger.mask -Game:$Game -Sprites:$Sprites -SignedCode $signedCode
    if($presentation){
        $null=& "$root/tools/build-presentation.ps1" -Target server -OutFile "$temp/presentation.wanglib"
        $rcLines+='315 RCDATA "presentation.wanglib"'
        Add-Content -LiteralPath $hostUnit -Encoding ascii -Value '#define BE_PRESENTATION 1'
        & "$PSScriptRoot/emit-presentation.ps1" -Unit $hostUnit -Presentation $presentation
    }
    $particles=$false
    $renderPost=$postEnabled -or [bool]$presentation
    if ($renderPost) {
        Add-Content -LiteralPath $hostUnit -Encoding ascii -Value '#define BE_POST 1'
        $baseline=$postVolume
        if(!$baseline){
            $baseline=@{enabled=$false;brightness=0;contrast=256;saturation=256;vignette_strength=0
                vignette_radius=256;bloom_threshold=180;bloom_strength=0;tonemap=$false}
        }
        $shaderTarget=if($presentation){'d3d12-dynamic'}else{'d3d12'}
        $shader=& "$PSScriptRoot/post-shader.ps1" -Volume $baseline -Backend $shaderTarget
        Set-Content -LiteralPath "$temp/post.hlsl" -Encoding ascii -Value $shader
        $rcLines += '309 RCDATA "post-vs.cso"', '310 RCDATA "post-ps.cso"'
    }
    & "$PSScriptRoot/emit-hlsl.ps1" -Post:$renderPost -Directory $temp -Fxc (Join-Path (Split-Path $rc) 'fxc.exe') -Sprites:$Sprites -StaticTwoTextures:$StaticTwoTextures
    $rcLines += '305 RCDATA "vertex.cso"', '306 RCDATA "pixel.cso"'
    Add-Content -LiteralPath $hostUnit -Encoding utf8NoBOM -Value ('#define BE_BASE_SCENE_SHA256 "'+$digest+'"')
    if ($Game) {
        $units=$layout.Title.ToCharArray() | ForEach-Object { [int]$_ }
        Add-Content -LiteralPath $hostUnit -Encoding ascii -Value ('static const wchar_t projectTitle[] = {'+($units -join ',')+',0};')
    }
    $suffix=if ($PreviewOnly) { 'BlackEngine/Player' } else { $layout.Cache }
    Add-Content -LiteralPath $hostUnit -Encoding ascii -Value ('#define BE_CACHE L"%LOCALAPPDATA%\\'+$suffix.Replace('/','\\')+'\\"')
    if ($Game) {
        $currentMap=& $padLoader -Project $Project
        if (((& $padLoader -Map $currentMap) -join ',') -cne ($bindings -join ',')) {
            throw 'Project gamepad bindings changed during native generation'
        }
        & "$PSScriptRoot/emit-gamepad.ps1" $hostUnit -GamepadMap $bindings
        & "$PSScriptRoot/emit-keyboard.ps1" $hostUnit -KeyboardMap $keys -Sprites:$Sprites
    }
    if($Game -and !$Sprites -and $ModuleDirectory -and
       (Get-Content -LiteralPath "$ModuleDirectory/modules.json" -Raw | ConvertFrom-Json).compiled -ccontains 'src/runtime/PlayerHud.wang'){
        Add-Content -LiteralPath $hostUnit -Encoding ascii -Value '#define BE_PLAYER_HUD 1'
    }
    & "$PSScriptRoot/emit-audio.ps1" $hostUnit
    $logSuffix=if ($Game) { 'Games\\'+$layout.Id+'\\logs' } else { 'Logs\\Player' }
    Add-Content -LiteralPath $hostUnit -Encoding ascii -Value ('#define BE_LOG_SUFFIX L"\\BlackEngine\\'+$logSuffix+'"')
    & "$PSScriptRoot/emit-log.ps1" $hostUnit
    Add-Content -LiteralPath $hostUnit -Encoding ascii -Value '#define BE_D3D12 1'
    if ($RecoveryProbe) { Add-Content -LiteralPath $hostUnit -Encoding ascii -Value '#define BE_RECOVERY_PROBE 1' }
    if ($FrameCount) { & "$PSScriptRoot/emit-frame-budget.ps1" $hostUnit $FrameCount }
    if ($Game) { & "$PSScriptRoot/emit-game-window.ps1" -Unit $hostUnit -Hud $Hud }
    if ($MatrixCount) { & "$PSScriptRoot/emit-replay-matrix.ps1" $hostUnit $MatrixStart $MatrixCount }
    & "$PSScriptRoot/emit-host.ps1" $hostUnit -Sprites:$Sprites -GraphicsBackend $GraphicsBackend
    if ($rcLines.Count) {
        Push-Location -LiteralPath $temp
        try {
            $rcLines | Set-Content -LiteralPath player.rc -Encoding ascii
            & $rc /nologo /fo player.res player.rc
            if ($LASTEXITCODE) { throw 'Windows SDK resource compilation failed' }
        } finally { Pop-Location }
        $resources += "$temp/player.res"
    }
    $exe = "$temp/BlackEnginePlayer.exe"
    $flags = @(
        '/nologo','/std:c++17','/O2','/DNDEBUG','/MT','/utf-8','/EHsc','/guard:cf'
        "/I$vc/include", "/I$include/ucrt", "/I$include/shared", "/I$include/um", "/I$include/winrt", "/I$root/tools/ios"
        "/Fo$temp/player.obj", "/Fe$exe", $hostUnit, $embed.library
        '/link','/MANIFEST:NO','/SUBSYSTEM:WINDOWS','/MACHINE:X64','/OPT:REF','/OPT:ICF','/DYNAMICBASE','/NXCOMPAT','/HIGHENTROPYVA','/GUARD:CF'
        "/LIBPATH:$vc/lib/x64", "/LIBPATH:$lib/ucrt/x64", "/LIBPATH:$lib/um/x64", 'user32.lib','gdi32.lib'
    )+$embed.nativeLibraries
    if ($protected) { $flags+=@('winhttp.lib','shell32.lib','ole32.lib','uuid.lib') }
    if ($presentation) { $flags+=@('winhttp.lib','bcrypt.lib','crypt32.lib','shell32.lib','ole32.lib','uuid.lib') }
    & "$vc/bin/Hostx64/x64/cl.exe" @resources @flags
    if ($LASTEXITCODE) { throw 'Windows player native compile/link failed' }
    if ($ModuleDirectory) { Assert-BePublishedModules $exe $expectedModules }
    if ($Game) {
        $currentKeys=& $keyLoader -Project $Project -Sprites:$Sprites
        if (($currentKeys -join ',') -cne ($keys -join ',')) { throw 'Project keyboard bindings changed during native generation' }
        $confirmedPost=$null
        $null=& "$root/tools/read-post-settings.ps1" -Project $Project -Digest ([ref]$confirmedPost)
        if ($confirmedPost -cne $postDigest) { throw 'Post Processing changed during build. Rebuild the player.' }
    }
    if ($PreviewOnly) {
        # Dev loop only. Do not write a release EXE or MSI or replace installed evidence.
        $name=if ($MatrixCount) { 'Matrix.exe' } elseif ($RecoveryProbe) { 'Recovery.exe' } elseif ($FrameCount) { 'FrameBudget.exe' } else { 'LivePlayer.exe' }
        [IO.File]::Copy($exe,"$OutDir/$name")
        if ($Game -and $name -ceq 'LivePlayer.exe') { "live-emitter=$([int]$particles)" }
        return
    }
    foreach ($name in 'update-player.ps1','update-bundle.ps1') {
        $source="$root/tools/$name"
        if ($Game) {
            # Ship a safe default even when a user runs the installed
            # updater directly. The generic scripts remain profile-neutral.
            $scriptText=[IO.File]::ReadAllText($source)
            # Scope the signed message, not just its directory. Require an
            # exact sentinel so upstream refactors cannot ship an unbound CLI.
            $marker='$boundApplicationId = '''''
            if ([regex]::Matches($scriptText,'(?m)^'+[regex]::Escape($marker)+'\r?$').Count -ne 1) {
                throw "Cannot bind project signatures in $name"
            }
            $scriptText=$scriptText.Replace($marker,('$boundApplicationId = '''+$layout.Id+''''))
            if ($name -eq 'update-bundle.ps1') {
                # Match the generated program, not the current project files.
                # A profile flag must never enable a stripped particle pass.
                $caps=@{ boundParticleSupport=[bool]$particles; boundSpriteProfile=[bool]$Sprites }
                foreach ($cap in $caps.Keys) {
                    $marker='$'+$cap+' = $null'
                    if ([regex]::Matches($scriptText,'(?m)^'+[regex]::Escape($marker)+'\r?$').Count -ne 1) {
                        throw "Cannot bind $cap in $name"
                    }
                    $scriptText=$scriptText.Replace($marker,('$'+$cap+' = $'+$caps[$cap].ToString().ToLowerInvariant()))
                }
            }
            $default="(Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'BlackEngine/Player')"
            if ([regex]::Matches($scriptText,[regex]::Escape($default)).Count -ne 1) {
                throw "Cannot bind project cache in $name"
            }
            $scriptText=$scriptText.Replace($default,('(Join-Path $env:LOCALAPPDATA '''+$layout.Cache+''')'))
            if ($Sprites) {
                $switch='[switch]$Sprites,'
                if ([regex]::Matches($scriptText,[regex]::Escape($switch)).Count -ne 1) {
                    throw "Cannot bind sprite validation in $name"
                }
                $scriptText=$scriptText.Replace($switch,'[switch]$Sprites=$true,')
            }
            [IO.File]::WriteAllText("$temp/$name",$scriptText)
        } else { Copy-Item -LiteralPath $source -Destination $temp }
    }
    $probe = @{ BaseScene=$BaseScene; BaseTexture=$BaseTexture; BaseAudio=$BaseAudio; Scene=$Scene; GraphRgb=$GraphRgb; Game=$Game; Project=$Project }
    if ($ProbeAtlas) {Assert-BePlayerInput $ProbeAtlas; $probe.ProbeAtlas=$ProbeAtlas}
    if ($Sprites) { $probe.Sprites=$true }
    $probe.GraphicsBackend=$GraphicsBackend
    if ($Game -and $Height -gt $Width) { $probe.Portrait=$true }
    if ($Game) { $probe.Identity=$Identity }
    $proof = "$root/$($layout.Evidence)/native"
    if ($Game -and !$VerifyInstall -and $OutDir -ne [IO.Path]::GetFullPath("$root/dist/projects/$($layout.Id)/windows")) {
        $proof = "$OutDir/evidence"
    }
    & "$PSScriptRoot/probe.ps1" $exe $proof @probe
    $name = "blackengine-player-$Version-windows-x64.msi"
    $source="$PSScriptRoot/player.wxs"
    if ($Game) {
        $source="$temp/project.wxs"
        Write-PlayerPackage $layout $source
    }
    & $wix build -arch x64 -d "Version=$Version" -d "SourceDir=$temp" -o "$temp/$name" $source
    if ($LASTEXITCODE) { throw 'WiX player MSI build failed' }
    $sums = foreach ($file in 'BlackEnginePlayer.exe','update-player.ps1','update-bundle.ps1',$name) {
        Copy-Item -LiteralPath "$temp/$file" -Destination $OutDir -Force
        (Get-FileHash -LiteralPath "$OutDir/$file" -Algorithm SHA256).Hash + "  $file"
    }
    $sums | Set-Content -LiteralPath "$OutDir/SHA256SUMS.txt" -Encoding ascii
    "MSI=$OutDir/$name"
    $sums
    if ($VerifyInstall) { & "$PSScriptRoot/verify.ps1" "$OutDir/$name" -ExpectedIcon "$temp/app.ico" @probe }
} finally {
    # Remove only files directly inside our own unique compiler temp directory.
    Get-ChildItem -LiteralPath $temp -File | Remove-Item -Force
    Remove-Item -LiteralPath $temp
}
