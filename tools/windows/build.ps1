#requires -Version 7.5
param([string]$Entry, [string]$ModuleDirectory, [string]$Version, [string]$OutDir, [switch]$VerifyInstall,
      [string]$BaseTexture, [string]$BaseAudio, [string]$Scene, [string]$GraphRgb,
    [ValidateRange(240,8192)][int]$Width=1920,
    [ValidateRange(240,8192)][int]$Height=1080,
    [string]$IconDir="$PSScriptRoot/../../assets/branding/default",
    [string]$BaseScene, [string]$MainScene, [switch]$Game, [string]$Project, [switch]$PreviewOnly, [switch]$Sprites,
    [ValidateSet('', 'player-position')][string]$Hud='',
    [System.Collections.IDictionary]$Identity,[string]$HotSchema,[switch]$EditorPlay,
    [ValidateRange(1000,120000)][int]$FrameCount, [switch]$RecoveryProbe,
    [ValidateRange(0,131071)][int]$MatrixStart, [ValidateRange(1,131072)][int]$MatrixCount,
    [ValidateSet('wgl','d3d12')][string]$GraphicsBackend='d3d12',
    [int[]]$GamepadMap, [int[]]$KeyboardMap)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../player-boundary.ps1"
foreach ($path in $Entry,$Scene,$BaseScene,$MainScene,$BaseTexture,$BaseAudio,"$IconDir/app.ico") {
    Assert-BePlayerInput $path
}
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') {
    throw 'The Windows player requires a Windows x64 build host'
}
if ($Game -and (!$BaseScene -or !$Entry)) { throw 'Project gameplay requires a cooked BaseScene and staged Wang Entry' }
if ($Hud -and !$Game) { throw 'Hud requires project gameplay' }
if (!$Game -and $PSBoundParameters.ContainsKey('GamepadMap')) { throw 'GamepadMap requires a Wang game' }
if (!$Game -and $PSBoundParameters.ContainsKey('KeyboardMap')) { throw 'KeyboardMap requires a Wang game' }
if ($Sprites -and (!$Game -or !$BaseTexture)) { throw 'Sprites requires a Wang game and a base atlas' }
$hot=$PSBoundParameters.ContainsKey('HotSchema')
if ($EditorPlay -and (!$hot -or !$PreviewOnly -or !$Game -or !$Project)) {
    throw 'EditorPlay requires a private gameplay preview with HotSchema'
}
if (($MatrixCount -or $PSBoundParameters.ContainsKey('MatrixStart')) -and
    (!$MatrixCount -or $MatrixStart+$MatrixCount -gt 131072 -or !$Game -or !$PreviewOnly -or $Sprites -or
     $VerifyInstall -or $FrameCount -or $RecoveryProbe -or $hot -or $Width -ne 320 -or $Height -ne 240)) {
    throw 'Matrix requires a private 320x240 3D preview and a valid shard'
}
if ($RecoveryProbe -and (!$Game -or !$PreviewOnly -or $GraphicsBackend -ne 'd3d12' -or $VerifyInstall -or $FrameCount -or $hot)) {
    throw 'RecoveryProbe requires a private D3D12 preview game without code watching or benchmarking'
}
if ($FrameCount -and (!$PreviewOnly -or !$Game -or $VerifyInstall -or $hot)) {
    throw 'FrameCount requires a private preview game without code watching'
}
if ($hot -and (!$PreviewOnly -or !$Game -or $VerifyInstall -or $HotSchema -cnotmatch '\A[0-9a-f]{64}\z')) {
    throw 'HotSchema requires a private preview game and a lowercase SHA-256 schema'
}
$root = (Get-Item "$PSScriptRoot/../..").FullName
. "$PSScriptRoot/identity.ps1"
$postVolume=$null
$postDigest=$null
if ($Game) {
    $postVolume=& "$root/tools/read-post-settings.ps1" -Project $Project -Digest ([ref]$postDigest)
}
$postEnabled=$null -ne $postVolume -and $postVolume.enabled
if ($Game -or $Project -or $PSBoundParameters.ContainsKey('Identity')) {
    if (!$Game -or !$Project -or !$Identity -or $Version) { throw 'Project games require an identity, not a separate MSI version' }
    $layout=Get-PlayerLayout $Identity
    $current=& "$root/tools/player-identity.ps1" -Project $Project
    if ($current.applicationId -cne $layout.Id -or $current.version -cne $layout.Version -or
        $current.build -ne $layout.Build -or $current.title -cne $layout.Title) {
        throw 'Project identity changed during staging'
    }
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
    Copy-Item -LiteralPath "$IconDir/app.ico" -Destination "$temp/app.ico"
    Copy-Item -LiteralPath "$PSScriptRoot/BlackEngine.manifest" -Destination "$temp/BlackEngine.manifest"
    $rcLines = @('1 24 "BlackEngine.manifest"','101 ICON "app.ico"')
    if ($ModuleDirectory) {
        if (!$Game -or !$Identity) { throw 'Module inventory requires a project player' }
        $set=Read-BePlayerModules $ModuleDirectory 'windows' $Identity.applicationId $Identity.version $Identity.build
        $expectedModules=$set.Manifest
        foreach ($name in $set.Files.Keys) { [IO.File]::WriteAllBytes("$temp/$name",$set.Files[$name]) }
        $rcLines+='311 RCDATA "modules.json"','312 RCDATA "gameplay.pack.json"','313 RCDATA "gameplay.wanglib"'
    }
    if ($BaseTexture) {
        # RCDATA keeps the exact BE3 bytes inside the PE. No separate file
        # to locate, install or accidentally leave behind on a downgrade.
        $inputTexture = Get-Item -LiteralPath $BaseTexture
        if ($inputTexture.Length -gt 16777228) { throw 'Oversize base texture' }
        Copy-Item -LiteralPath $inputTexture.FullName -Destination "$temp/base.betex"
        $textureBytes=[IO.File]::ReadAllBytes("$temp/base.betex")
        & "$root/tools/update-player.ps1" -Texture -ValidatePayload $textureBytes
        if ($Sprites -and ([Text.Encoding]::ASCII.GetString($textureBytes,0,4) -cne 'BTX1' -or
            [BitConverter]::ToUInt32($textureBytes,4) -ne 512 -or [BitConverter]::ToUInt32($textureBytes,8) -ne 512)) {
            throw 'Sprite atlas must be a single 512x512 BTX1 texture'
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
            if ($stream.Length -lt 216 -or $stream.Length -gt 8650836 -or ($stream.Length-84)%132) {
                throw 'Invalid base BE2 size'
            }
            $bytes = [byte[]]::new($stream.Length)
            $stream.ReadExactly($bytes,0,$bytes.Length)
        } finally { $stream.Dispose() }
        $pair = if ($BaseTexture) { @{PairedTexture=[IO.File]::ReadAllBytes("$temp/base.betex")} }
                else { @{Independent=$true} }
        & "$root/tools/update-player.ps1" -Scene -ValidatePayload $bytes @pair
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
    if (!$Entry) { $Entry = "$root/src/WindowsPlayer.wang" }
    Assert-BeEmbedHostRequired "Windows player"
    $unit = @(Get-ChildItem -LiteralPath $temp -File -Filter '*.cpp')
    if ($unit.Count -ne 1) { throw 'Expected a single Wang translation unit' }
    $particles=$Game -and (Select-String -LiteralPath $unit[0].FullName -SimpleMatch 'static WValue fn_m0__project_vfx_create(' -Quiet)
    if ($postEnabled) {
        Add-Content -LiteralPath $unit[0].FullName -Encoding ascii -Value '#define BE_POST 1'
        $shader=& "$PSScriptRoot/post-shader.ps1" -Volume $postVolume -Backend $GraphicsBackend
        if ($GraphicsBackend -eq 'wgl') {
            Add-Content -LiteralPath $unit[0].FullName -Encoding ascii -Value $shader
        } else {
            Set-Content -LiteralPath "$temp/post.hlsl" -Encoding ascii -Value $shader
            $rcLines += '309 RCDATA "post-vs.cso"', '310 RCDATA "post-ps.cso"'
        }
    }
    if ($GraphicsBackend -eq 'd3d12') {
        & "$PSScriptRoot/emit-hlsl.ps1" -Post:$postEnabled -Directory $temp -Fxc (Join-Path (Split-Path $rc) 'fxc.exe') -Sprites:$Sprites -Particles:$particles
        $rcLines += '305 RCDATA "vertex.cso"', '306 RCDATA "pixel.cso"'
        if ($particles) { $rcLines += '307 RCDATA "particle-vs.cso"', '308 RCDATA "particle-ps.cso"' }
    }
    if ($BaseScene) {
        Add-Content -LiteralPath $unit[0].FullName -Encoding utf8NoBOM -Value ('#define BE_BASE_SCENE_SHA256 "'+$digest+'"')
    }
    if ($Game) {
        $bridge=@{}
        if ($hot) { $bridge.HotSchema=$HotSchema }
        if (!$PreviewOnly -or $EditorPlay) {
            $src=[IO.Path]::GetFullPath((Join-Path (Split-Path $Entry) 'project'))
            $schema=& "$PSScriptRoot/profile-schema.ps1" -Source $src
        }
        if ($EditorPlay) {
            Add-Content -LiteralPath $unit[0].FullName -Encoding ascii -Value @('#define BE_EDITOR_PLAY 1',
                ('#define BE_PROFILE_SCHEMA "'+$schema+'"'))
        }
        & "$root/tools/emit-game.ps1" -Unit $unit[0].FullName @bridge
        if ($hot -ne (Select-String -LiteralPath $unit[0].FullName -Pattern '^#define BE_HOT_SCHEMA ' -Quiet)) {
            throw 'Unexpected gameplay reload configuration'
        }
        $spriteBridge=Select-String -LiteralPath $unit[0].FullName -Pattern '^#define BE_PROJECT_SPRITES 1\s*$' -Quiet
        if ([bool]$Sprites -ne $spriteBridge) { throw 'Staged gameplay ABI does not match the sprite profile' }
        if (!$PreviewOnly) {
            # Reuse the checked BES1 codec, never the opt-in DLL loader. Bind
            # the save to the staged project sources, not a machine path.
            if ([IO.File]::Exists("$src/Duo.wang")) {
                if (!(Select-String -LiteralPath $unit[0].FullName -SimpleMatch 'static WValue fn_m0__project_duo(' -Quiet)) {
                    throw 'Missing Wang project_duo entry for src/Duo.wang'
                }
                Add-Content -LiteralPath $unit[0].FullName -Encoding ascii -Value '#define BE_PROJECT_DUO 1'
            }
            Add-Content -LiteralPath $unit[0].FullName -Encoding ascii -Value ('#define BE_HOT_SCHEMA "'+$schema+'"')
            & "$root/tools/game-snapshot.ps1" -Unit $unit[0].FullName
            Add-Content -LiteralPath $unit[0].FullName -Encoding ascii -Value '#undef BE_HOT_SCHEMA'
        }
        if (!$PreviewOnly -or $EditorPlay) {
            Add-Content -LiteralPath $unit[0].FullName -Encoding ascii -Value @(
                '#define BE_PROFILE_IDS 1',('#define BE_APP_ID "'+$layout.Id+'"'))
        }
        Add-Content -LiteralPath $unit[0].FullName -Encoding utf8NoBOM -Value @'
#if !BE_PROJECT_GAME
#error Missing project gameplay ABI
#endif
'@
        $title=$layout.Title
        $units = $title.ToCharArray() | ForEach-Object { [int]$_ }
        Add-Content -LiteralPath $unit[0].FullName -Encoding ascii -Value ('static const wchar_t projectTitle[] = {'+($units -join ',')+',0};')
    }
    # Live sessions write a temporary BlackEngine/Player cache. Installed
    # games and project-local --preview both use the persisted ID suffix.
    $suffix=if ($PreviewOnly) { 'BlackEngine/Player' } else { $layout.Cache }
    Add-Content -LiteralPath $unit[0].FullName -Encoding ascii -Value ('#define BE_CACHE L"%LOCALAPPDATA%\\'+$suffix.Replace('/','\\')+'\\"')
    if ($Game) {
        $currentMap=& $padLoader -Project $Project
        if (((& $padLoader -Map $currentMap) -join ',') -cne ($bindings -join ',')) {
            throw 'Project gamepad bindings changed during native generation'
        }
        & "$PSScriptRoot/emit-gamepad.ps1" $unit[0].FullName -GamepadMap $bindings
        & "$PSScriptRoot/emit-keyboard.ps1" $unit[0].FullName -KeyboardMap $keys -Sprites:$Sprites
    }
    & "$PSScriptRoot/emit-audio.ps1" $unit[0].FullName
    $logSuffix=if ($Game) { 'Games\\'+$layout.Id+'\\logs' } else { 'Logs\\Player' }
    Add-Content -LiteralPath $unit[0].FullName -Encoding ascii -Value ('#define BE_LOG_SUFFIX L"\\BlackEngine\\'+$logSuffix+'"')
    & "$PSScriptRoot/emit-log.ps1" $unit[0].FullName
    if ($GraphicsBackend -eq 'd3d12') {
        Add-Content -LiteralPath $unit[0].FullName -Encoding ascii -Value '#define BE_D3D12 1'
        if ($RecoveryProbe) { Add-Content -LiteralPath $unit[0].FullName -Encoding ascii -Value '#define BE_RECOVERY_PROBE 1' }
    }
    if ($FrameCount) { & "$PSScriptRoot/emit-frame-budget.ps1" $unit[0].FullName $FrameCount }
    if ($hot) { & "$PSScriptRoot/emit-game-loader.ps1" $unit[0].FullName }
    if ($particles) { & "$root/tools/emit-particles.ps1" $unit[0].FullName }
    if ($Game) { & "$PSScriptRoot/emit-game-window.ps1" $unit[0].FullName -Hud $Hud }
    if ($MatrixCount) { & "$PSScriptRoot/emit-replay-matrix.ps1" $unit[0].FullName $MatrixStart $MatrixCount }
    if ($Game -and (!$PreviewOnly -or $EditorPlay)) {
        & "$PSScriptRoot/emit-player-profile.ps1" $unit[0].FullName
        & "$PSScriptRoot/emit-sync-client.ps1" $unit[0].FullName
        & "$PSScriptRoot/emit-sync-session.ps1" $unit[0].FullName
    }
    & "$PSScriptRoot/emit-host.ps1" $unit[0].FullName -Sprites:$Sprites -GraphicsBackend $GraphicsBackend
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
        '/nologo','/std:c++17','/O2','/DNDEBUG','/DWANG_MODE_APP','/MT','/utf-8','/EHsc','/guard:cf'
        "/I$vc/include", "/I$include/ucrt", "/I$include/shared", "/I$include/um", "/I$include/winrt"
        "/Fo$temp/player.obj", "/Fe$exe", $unit[0].FullName
        '/link','/MANIFEST:NO','/SUBSYSTEM:WINDOWS','/MACHINE:X64','/OPT:REF','/OPT:ICF','/DYNAMICBASE','/NXCOMPAT','/HIGHENTROPYVA','/GUARD:CF'
        "/LIBPATH:$vc/lib/x64", "/LIBPATH:$lib/ucrt/x64", "/LIBPATH:$lib/um/x64", 'user32.lib','gdi32.lib'
    )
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
