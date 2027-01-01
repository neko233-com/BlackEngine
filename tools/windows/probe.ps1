# Independent channels, then BE4: hot replacement and offline restart.
# No player process receives a source asset path.
param([string]$Exe,[string]$OutputDir,[string]$BaseTexture,[string]$BaseAudio,[string]$Scene,[string]$GraphRgb,[string]$BaseScene,
      [switch]$Game,[string]$Project,[switch]$Portrait,[switch]$Sprites,[System.Collections.IDictionary]$Identity,[string]$ProbeAtlas,[switch]$WideEmbeddedPng,
      [ValidateSet('d3d12')][string]$GraphicsBackend='d3d12')
$ErrorActionPreference = 'Stop'
if ($WideEmbeddedPng -and (!$Game -or !$Project -or !$Identity -or $Sprites -or !$BaseTexture -or !$BaseScene)) {
    throw 'WideEmbeddedPng probe requires an identified 3D project and embedded scene and texture'
}
. "$PSScriptRoot/renderer-probe.ps1"
$rendererName = $GraphicsBackend.ToUpperInvariant()
$dir = [IO.Directory]::CreateDirectory($OutputDir).FullName
$embeddedSize = if ($BaseTexture) { (Get-Item -LiteralPath $BaseTexture).Length } else { 0 }
$baseBank = if ($BaseAudio) { (Get-FileHash -LiteralPath $BaseAudio).Hash } else { 'none' }
function Get-ProbeProfile {
    # Preserve the original strict route for raw executable probes. For
    # profile builds identify the actual fixtures, not filenames, IDs,
    # observed colors or animation (which would mask rendering faults).
    if ($Game) { return 'game' }
    if ($BaseScene) {
        if ($sceneDigest -eq '5A7940916CB75B6B17F8D0E73ABDE7E429A14FF52FD6CB6CB8CA3BF963470E5C' -and
            $textureDigest -eq '0F4289030E102E9059A7B8AAF9ECCE97B53A795EA1A3086DBA08F261E497BF21' -and
            $baseBank -eq '09FFF018088CD378964256358AB79319C3956A8C799E0533788C6B3D14B48D9A') { return 'models' }
        return 'authored'
    }
    if (!$Scene) { return 'auto' }
    if ($GraphRgb -and $GraphRgb -notin 'F45B40','3B91FF') { return 'authored' }
    if ($baseBank -notin 'none','09FFF018088CD378964256358AB79319C3956A8C799E0533788C6B3D14B48D9A') { return 'authored' }
    if ($BaseTexture -and $textureDigest -notin @(
        '0BA9FBBCF04BD11304FF6BD04ED24EEAA0DED93504222FDAC2DA2A811321A336' # player
        '0F4289030E102E9059A7B8AAF9ECCE97B53A795EA1A3086DBA08F261E497BF21' # warm
        '592F3B546297477E6EA281442E11C6D5CADA4DB6661BAAAD665B0B81D81F5D41' # cool
    )) { return 'authored' }
    # Pin the source snapshot so editing assets/player.scene.json itself
    # works too. Ignore BOM and Windows checkout line endings.
    $source = [IO.File]::ReadAllText((Get-Item -LiteralPath $Scene).FullName).Replace([string][char]13,'')
    switch ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($source)))) {
        '71E850395E58C5F7CFB6F780D3FE22199E160DBD1D78A403D86C5AC2C417B2C4' { return 'player' }
        'FDA7D95EC96F53EE1224275DA44D40E65006EBD178326A50FDD259065DCFBBB0' { return 'layers' }
        'F30B6CBB77017A300951F755FD1568FA57793DC690AEBD6BCFA8057BC8E8F54E' { return 'behavior' }
        'AD288AF2046809036ED00E97D676715E84DC55472FC9AA524875A9AB87FFB5A6' { return 'behavior' }
        default { return 'authored' }
    }
}
$pe = [System.Reflection.PortableExecutable.PEReader]::new([IO.File]::OpenRead($Exe))
try {
    $headers = $pe.PEHeaders
    if ($pe.HasMetadata -or $headers.CoffHeader.Machine -ne 'Amd64' -or
        $headers.PEHeader.Magic -ne 'PE32Plus' -or $headers.PEHeader.Subsystem -ne 'WindowsGui') {
        throw 'Expected an unmanaged Windows x64 GUI executable'
    }
    $headers.PEHeader | Select-Object Magic,Subsystem,DllCharacteristics | Format-List | Out-File "$dir/pe.txt"
} finally { $pe.Dispose() }
$updater = Join-Path (Split-Path -Parent $Exe) 'update-player.ps1'
$bundleUpdater = Join-Path (Split-Path -Parent $Exe) 'update-bundle.ps1'
$embeddedDepth = 1
if ($BaseTexture) {
    & $updater -Texture -EmbeddedPlatform windows -ValidatePayload ([IO.File]::ReadAllBytes($BaseTexture)) -LayerCount ([ref]$embeddedDepth) -WideEmbeddedPng:$WideEmbeddedPng
    $textureDigest = (Get-FileHash -LiteralPath $BaseTexture).Hash
}
if ($BaseScene) {
    $sceneBytes = [IO.File]::ReadAllBytes((Get-Item -LiteralPath $BaseScene).FullName)
    $sceneDigest = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($sceneBytes))
    $baseDepth = 0
    & $updater -Scene -ValidatePayload $sceneBytes -LayerCount ([ref]$baseDepth)
    if ($baseDepth -gt $embeddedDepth) { throw 'Insufficient base texture depth' }
    $hasTable = [BitConverter]::ToSingle($sceneBytes,84) -eq -16777216
    $baseTriangles = ($sceneBytes.Length-84)/132 - 3*[int]$hasTable
}
# Project proof directories may be deeply nested. Keep the simulated
# LOCALAPPDATA independent of their depth and of MSI application ID length.
$profileParent = [IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetTempPath())
$profileRoot = [IO.Directory]::CreateTempSubdirectory('be-win-probe-').FullName
. "$PSScriptRoot/identity.ps1"
$layout=Get-PlayerLayout $Identity
$cache=Join-Path $profileRoot $layout.Cache
$null=[IO.Directory]::CreateDirectory($cache)
$override = "$cache/active.rgb.txt"
$mesh = "$cache/active.bemesh"
$texture = "$cache/active.betex"
$proc = [Diagnostics.Process]::new()
$start = $proc.StartInfo
$start.FileName = $Exe
# Geometry/upgrade/signed-update fixtures below rely on the stock keys.
# test-keyboard.ps1 uses the ordinary --verify route for project bindings.
$start.Arguments = $Game ? '--verify-reference' : '--verify'
$start.WorkingDirectory = $dir
$start.UseShellExecute = $false
$start.CreateNoWindow = $true
$start.WindowStyle = 'Hidden'
$start.RedirectStandardInput = $true
$start.RedirectStandardOutput = $true
$start.RedirectStandardError = $true
$start.Environment['LOCALAPPDATA'] = $profileRoot
$frameWidth,$frameHeight = if (!$Game) { 320,180 } elseif ($Portrait) { 540,960 } else { 960,540 }
$frame = [byte[]]::new($frameWidth*$frameHeight*4)
$metrics = [Collections.Generic.List[object]]::new()
. "$PSScriptRoot/read-frame.ps1"
function Write-Mesh([single[]]$Data, [string]$Path) {
    $bytes = [byte[]]::new($Data.Length * 4)
    [Buffer]::BlockCopy($Data,0,$bytes,0,$bytes.Length)
    $temp = "$Path.tmp"
    [IO.File]::WriteAllBytes($temp,$bytes)
    [IO.File]::Move($temp,$Path,$true)
}
function Sign-TestIndex([string]$Message,[Security.Cryptography.ECDsa]$Key) {
    $inputText=if ($Game) { "BEP1:$($layout.Id):$Message" } else { $Message }
    $sig = $Key.SignData([Text.Encoding]::ASCII.GetBytes($inputText),
        [Security.Cryptography.HashAlgorithmName]::SHA256,
        [Security.Cryptography.DSASignatureFormat]::IeeeP1363FixedFieldConcatenation)
    return $Message+':'+[Convert]::ToBase64String($sig)
}
function Start-Probe {
    $script:started = $proc.Start()
    $script:playerTrace = $proc.StandardError.ReadToEndAsync()
}
function Stop-Probe([int]$ExpectedUploads, [int]$ExpectedCommits=0) {
    $proc.StandardInput.Close()
    if (-not $proc.WaitForExit(5000) -or $proc.ExitCode -ne 0) { throw 'Player did not exit cleanly' }
    $log = $script:playerLog = $playerTrace.GetAwaiter().GetResult().Trim()
    $renderer = Get-PlayerRenderer -Log $log -GraphicsBackend $GraphicsBackend
    $script:requiredDepth = $renderer.Required
    if ($log -notmatch "^BE5 bank=$baseBank\r?\n" -or $log -match 'XAudio2 failed|BE5 play cue=\d+ gain=(?!0 )') {
        throw "Unexpected embedded BAK1, device error or incorrect probe gain: $log"
    }
    if ($log -notmatch "(?m)^BE3 embedded bytes=$embeddedSize\r?$") { throw "Unexpected embedded texture: $log" }
    if ($BaseScene -and ($log -notmatch "(?m)^BE2(?:/BEM3)? resource=303 bytes=$($sceneBytes.Length) sha256=$sceneDigest\r?$" -or
        $log -notmatch "(?m)^BE2 embedded triangles=$baseTriangles\r?$" -or
        $renderer.Required -ne $baseDepth)) {
        throw "Incorrect BE2 resource, GPU vertex count or texture depth: $log"
    }
    if ($renderer.Depth -ne $embeddedDepth -or
        ($BaseTexture -and $log -notmatch "BE3 embedded sha256=$textureDigest")) { throw "Incorrect embedded GPU array: $log" }
    if ($log -notmatch "(?m)^BE4 commits=$ExpectedCommits\r?$") { throw "Unexpected bundle commits: $log" }
    if ($log -notmatch "(?m)^BE3 uploads=$ExpectedUploads\r?$") { throw "Unexpected texture upload count: $log" }
    "Player PID=$($proc.Id) $log"
}
try {
    # A single CCW, per-vertex RGB triangle also tests the minimum BE2 length.
    [single[]]$triangle = @(
        1,0,0,0, 0,1,0,0, 0,0,1,0, 0,0,0,1
        0,0,-1,1,0
        -0.8,-0.7,0, 0,0,1, 16711680, 0,0,0,0
         0.8,-0.7,0, 0,0,1, 65280, 0,0,0,0
         0.0, 0.8,0, 0,0,1, 255, 0,0,0,0
    )
    $probeProfile=Get-ProbeProfile
    "Windows probe profile=$probeProfile"
    Start-Probe
    $base = Read-Frame 'base' 0
    Stop-Probe 1 | Tee-Object -FilePath "$dir/renderer.txt"

    if ($Game) {
        . "$PSScriptRoot/game-probe.ps1"
        if ($strict) { . "$PSScriptRoot/game-settings-probe.ps1" }
        $metrics | ConvertTo-Json -Depth 5 | Set-Content "$dir/frames.json"
        "Verified project readbacks=$($metrics.Count) evidence=$dir"
        return
    }
    if ($probeProfile -eq 'models') {
        . "$PSScriptRoot/model-probe.ps1"
        $metrics | ConvertTo-Json | Set-Content "$dir/frames.json"
        "Verified model readbacks=$($metrics.Count) evidence=$dir"
        return
    }
    if ($probeProfile -eq 'authored') {
        . "$PSScriptRoot/authored-probe.ps1"
        $metrics | ConvertTo-Json | Set-Content "$dir/frames.json"
        "Verified authored readbacks=$($metrics.Count) evidence=$dir"
        return
    }
    $detected = if ($playerLog -match 'BE2 embedded behavior=[1-9]') { 'behavior' }
                elseif ($requiredDepth -gt 1) { 'layers' }
                else { 'player' }
    if ($probeProfile -notin 'auto',$detected) { throw "Expected $probeProfile, found $detected" }
    if ($detected -eq 'behavior') {
        . "$PSScriptRoot/behavior-probe.ps1"
        $metrics | ConvertTo-Json | Set-Content "$dir/frames.json"
        "Verified behavior readbacks=$($metrics.Count) evidence=$dir"
        return
    }
    if ($requiredDepth -gt 1) {
        # The independent channels are intentionally unavailable for
        # multi-layer geometry. Exercise BE4 and reject loose overrides.
        . "$PSScriptRoot/layers-probe.ps1"
        $metrics | ConvertTo-Json | Set-Content "$dir/frames.json"
        "Verified multi-layer readbacks=$($metrics.Count) evidence=$dir"
        return
    }
    Start-Probe
    if ((Read-Frame 'array-restart' 0) -ne $base) { throw 'Embedded image changed after restart' }
    $expectedUploads = 4
    $neutral = $base
    if ($BaseTexture) {
        # The first frame was already read from a clean profile. Upload the
        # source as a reference and require the same pixels as the PE resource.
        Copy-Item -LiteralPath $BaseTexture -Destination $texture
        if ((Read-Frame 'embedded-reference') -ne $base) { throw 'Bundled and independently supplied BE3 differ' }
        # Use white for the independent BE1/BE2 gates even if the user's
        # texture is black or exactly matches our signed BE3 fixture.
        [IO.File]::WriteAllBytes($texture,[byte[]]@(66,84,88,49, 1,0,0,0, 1,0,0,0, 255,255,255,255))
        $neutral = Read-Frame 'neutral'
        $expectedUploads += 2
    }
    $signer = [Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
    $publicKey = "$profileRoot/key.der"
    Write-Mesh $triangle "$profileRoot/scene.bemesh"
    $sceneDoc = Get-Content -Raw -LiteralPath "$PSScriptRoot/../../assets/player.scene.json" | ConvertFrom-Json
    $sceneDoc.nodes[1].mesh = 'pyramid'
    $sceneDoc.nodes[1].rgb = 'B659E7'
    $sceneDoc | ConvertTo-Json -Depth 8 | Set-Content "$profileRoot/custom.scene.json"
    & "$PSScriptRoot/../cook-scene.ps1" -Scene "$profileRoot/custom.scene.json" -OutFile "$profileRoot/custom.bemesh"
    & "$PSScriptRoot/../cook-texture.ps1" -OutFile "$profileRoot/detail.betex"
    if ($BaseTexture -and (Get-FileHash $BaseTexture).Hash -eq (Get-FileHash "$profileRoot/detail.betex").Hash) {
        # Keep v2 visibly distinct from the built-in palette for this test only.
        $variant = [IO.File]::ReadAllBytes("$profileRoot/detail.betex")
        for ($i=12; $i -lt $variant.Length; $i+=4) { $variant[$i] = 255 - $variant[$i] }
        [IO.File]::WriteAllBytes("$profileRoot/detail.betex",$variant)
    }
    [byte[]]$transparent = @(66,84,88,49, 1,0,0,0, 1,0,0,0, 0,0,0,0)
    [IO.File]::WriteAllBytes("$profileRoot/transparent.betex", $transparent)
    try {
        [IO.File]::WriteAllBytes($publicKey, $signer.ExportSubjectPublicKeyInfo())
        & "$PSScriptRoot/../publish-player.ps1" -Signer $signer -OutDir "$profileRoot/release" -Version 1 -Rgb '00FF00'
        & "$PSScriptRoot/../publish-player.ps1" -Signer $signer -OutDir "$profileRoot/models" -Version 1 -Mesh "$profileRoot/scene.bemesh"
        & "$PSScriptRoot/../publish-player.ps1" -Signer $signer -OutDir "$profileRoot/custom" -Version 2 -Mesh "$profileRoot/custom.bemesh"
        & "$PSScriptRoot/../publish-player.ps1" -Signer $signer -OutDir "$profileRoot/transparent" -Version 1 -Texture "$profileRoot/transparent.betex"
        & "$PSScriptRoot/../publish-player.ps1" -Signer $signer -OutDir "$profileRoot/detail" -Version 2 -Texture "$profileRoot/detail.betex"
        & "$PSScriptRoot/../publish-player.ps1" -Signer $signer -OutDir "$profileRoot/corrupt" -Version 3 -Texture "$profileRoot/transparent.betex"
    } finally { $signer.Dispose() }
    & $updater -SourceDir "$profileRoot/release" -PublicKey $publicKey -Cache $cache
    $new = Read-Frame 'updated'
    if ($new -eq $neutral) { throw 'No visible response to a new RGB override' }
    foreach ($bad in 'not-rgb','16777216','123456789') {
        [IO.File]::WriteAllText($override, $bad)
        if ((Read-Frame "reject-$bad") -ne $new) { throw 'Malformed update changed a running player' }
    }
    & $updater -Offline -PublicKey $publicKey -Cache $cache
    if ((Read-Frame 'offline') -ne $new) { throw 'Offline restoration differs from signed update' }
    Remove-Item -LiteralPath $override
    if ((Read-Frame 'rollback') -ne $neutral) { throw 'Neutral frame was not restored' }
    & $updater -Scene -SourceDir "$profileRoot/models" -PublicKey $publicKey -Cache $cache
    $scene = Read-Frame 'scene'
    if ($scene -eq $neutral) { throw 'Player did not load a valid signed scene' }
    $changed = $triangle.Clone()
    $changed[21] = -0.3
    Write-Mesh $changed $mesh
    $replaced = Read-Frame 'scene-replace'
    if ($replaced -in $scene,$neutral) { throw 'Equal-size atomic scene replacement was not visible' }
    foreach ($bad in @(@(0,[single]::NaN),@(1,16777216),@(27,0.5),@(31,2))) {
        $invalid = $triangle.Clone()
        $invalid[$bad[0]] = $bad[1]
        Write-Mesh $invalid $mesh
        if ((Read-Frame "scene-reject-$($bad[0])") -ne $replaced) { throw 'Invalid mesh displaced the active one' }
    }
    Write-Mesh ($triangle[0..52]) $mesh
    if ((Read-Frame 'scene-truncated') -ne $replaced) { throw 'Truncation displaced the active mesh' }
    & $updater -Scene -Offline -PublicKey $publicKey -Cache $cache
    if ((Read-Frame 'scene-offline') -ne $scene) { throw 'Offline signed scene restore failed' }
    & $updater -Scene -SourceDir "$profileRoot/custom" -PublicKey $publicKey -Cache $cache
    $cooked = Read-Frame 'cooked'
    if ($cooked -in $neutral,$new,$scene) { throw 'Cooked BE2 v2 did not replace the old scene' }
    $stale = $false
    try { & $updater -Scene -SourceDir "$profileRoot/models" -PublicKey $publicKey -Cache $cache }
    catch { if ($_.Exception.Message -notmatch 'Stale') { throw }; $stale = $true }
    if (!$stale -or (Read-Frame 'stale') -ne $cooked) { throw 'Stale signed scene replaced v2' }
    $texArgs = @{Texture=$true; PublicKey=$publicKey; Cache=$cache}
    & $updater @texArgs -SourceDir "$profileRoot/transparent"
    if ((Read-Frame 'texture-alpha-zero') -ne $cooked) { throw 'Transparent black changed BE2' }
    & $updater @texArgs -SourceDir "$profileRoot/detail"
    $combined = Read-Frame 'texture-cooked'
    if ($combined -eq $cooked) { throw 'BE3 had no effect on the active BE2 scene' }
    & $updater -Offline -PublicKey $publicKey -Cache $cache
    $bundleReference1 = Read-Frame 'texture-cooked-tint'
    if ($bundleReference1 -eq $combined) { throw 'BE1 override was lost' }
    Remove-Item -LiteralPath $override
    if ((Read-Frame 'texture-untint') -ne $combined) { throw 'BE3 did not survive BE1 removal' }
    Remove-Item -LiteralPath $mesh
    $textured = Read-Frame 'texture'
    if ($textured -in $neutral,$combined) { throw 'BE2 removal changed BE3 or retained old geometry' }

    # Signed stale release, wrong channel and a damaged payload must leave
    # the accepted index, the installed override and the actual GPU image alone.
    Copy-Item "$profileRoot/models/scene.txt" "$profileRoot/models/texture.txt"
    $corrupt = (Get-ChildItem "$profileRoot/corrupt/*.betex" -File).FullName
    $broken = $transparent.Clone()
    $broken[15] = 255
    [IO.File]::WriteAllBytes($corrupt,$broken)
    $accepted = (Get-FileHash "$cache/accepted.be3").Hash
    $current = (Get-FileHash $texture).Hash
    $badFeeds = @{ transparent='Stale'; models='manifest'; corrupt='integrity' }
    foreach ($feed in $badFeeds.Keys) {
        $rejected = $false
        try { & $updater @texArgs -SourceDir "$profileRoot/$feed" }
        catch { if ($_.Exception.Message -notmatch $badFeeds[$feed]) { throw }; $rejected = $true }
        if (!$rejected -or (Get-FileHash "$cache/accepted.be3").Hash -ne $accepted -or
            (Get-FileHash $texture).Hash -ne $current -or (Read-Frame "texture-reject-$feed") -ne $textured) {
            throw "Bad BE3 feed displaced the active texture: $feed"
        }
    }
    # Independently exercise the renderer's bounded decoder against damaged
    # local files. Inputs are replaced atomically inside the isolated profile.
    foreach ($bad in 'magic','zero','oversize','truncated','trailing') {
        $bytes = $transparent.Clone()
        switch ($bad) {
            magic { $bytes[0] = 0 }
            zero { $bytes[4] = 0 }
            oversize { $bytes[9] = 8 }
            truncated { $bytes = $bytes[0..14] }
            trailing { $bytes += @(1,2,3,4) }
        }
        [IO.File]::WriteAllBytes("$texture.tmp",$bytes)
        [IO.File]::Move("$texture.tmp",$texture,$true)
        if ((Read-Frame "texture-invalid-$bad") -ne $textured) { throw "Invalid texture accepted: $bad" }
    }
    Remove-Item -LiteralPath $texture
    if ((Read-Frame 'texture-reset') -ne $base) { throw 'BE3 removal did not restore the bundled scene' }
    if ((Read-Frame 'animate-120' 66) -eq $base) { throw 'Animated frame did not change' }
    Stop-Probe $expectedUploads | Tee-Object -FilePath "$dir/renderer.txt"
    if ($playerLog -match 'BE5 play|BE5 XAudio2') { throw 'Audio started without a gesture' }

    # Cold process, no source directory or remote URL, signed cache only.
    & $updater @texArgs -Offline
    Start-Probe
    if ((Read-Frame 'texture-offline-restart' 0) -ne $textured) { throw 'Restart lost the last signed texture' }
    # Equal byte length and restored last-write time: atomic replacement is
    # detected only by the new file identity, matching an OS watcher event.
    $sameA = [byte[]]@(66,84,88,49, 2,0,0,0, 2,0,0,0, 0,255,0,255, 0,255,0,255, 0,255,0,255, 0,255,0,255)
    $sameB = [byte[]]@(66,84,88,49, 2,0,0,0, 2,0,0,0, 0,0,255,255, 0,0,255,255, 0,0,255,255, 0,0,255,255)
    $original = [IO.File]::ReadAllBytes($texture)
    $stampA = (Get-Item -LiteralPath $texture).LastWriteTimeUtc
    [IO.File]::WriteAllBytes("$texture.tmp",$sameA)
    [IO.File]::Move("$texture.tmp",$texture,$true)
    (Get-Item -LiteralPath $texture).LastWriteTimeUtc = $stampA
    $frameA = Read-Frame 'texture-same-size-a'
    if ($frameA -eq $textured) { throw 'Same-size same-mtime replacement A was not visible' }
    $before = Get-Item -LiteralPath $texture
    [IO.File]::WriteAllBytes("$texture.tmp",$sameB)
    [IO.File]::Move("$texture.tmp",$texture,$true)
    (Get-Item -LiteralPath $texture).LastWriteTimeUtc = $before.LastWriteTimeUtc
    $after = Get-Item -LiteralPath $texture
    if ($after.Length -ne $before.Length -or $after.LastWriteTimeUtc -ne $before.LastWriteTimeUtc) {
        throw 'Same-size same-mtime texture fixture metadata differs'
    }
    $frameB = Read-Frame 'texture-same-size-b'
    if ($frameB -eq $frameA) { throw 'Same-size same-mtime replacement B was not visible' }
    [IO.File]::WriteAllBytes("$texture.tmp",$original)
    [IO.File]::Move("$texture.tmp",$texture,$true)
    (Get-Item -LiteralPath $texture).LastWriteTimeUtc = $stampA
    if ((Read-Frame 'texture-same-size-restore') -ne $textured) { throw 'Same-size restore did not match the signed texture' }
    if ((Read-Frame 'texture-animate-120' 66) -eq $textured) { throw 'Textured frame was not animated' }
    Stop-Probe 5 | Tee-Object -FilePath "$dir/renderer.txt" -Append
    if ($playerLog -notmatch '(?m)^BE6 watched=(\d+) reloads=(\d+) events=(\d+)\r?$') {
        throw "Missing native AssetManager watcher summary: $playerLog"
    }
    if ([int]$Matches[1] -lt 1 -or [int]$Matches[2] -lt 1 -or [int]$Matches[2] -ne [int]$Matches[3]) {
        throw "Native AssetManager watcher summary invalid: $($Matches[0])"
    }
    . "$PSScriptRoot/audio-probe.ps1"
    . "$PSScriptRoot/bundle-probe.ps1"
    . "$PSScriptRoot/graph-probe.ps1"
    . "$PSScriptRoot/array-channel-probe.ps1"
    $metrics | ConvertTo-Json | Set-Content "$dir/frames.json"
    "Verified readbacks=$($metrics.Count) evidence=$dir"
} catch {
    if ($started -and $proc.HasExited) { Write-Warning "Player exited $($proc.ExitCode): $($playerTrace.GetAwaiter().GetResult())" }
    throw
} finally {
    if ($started -and -not $proc.HasExited) {
        # Kill is asynchronous. Release the mapped PE before the outer
        # build cleans its compilation directory, preserving the real error.
        $proc.Kill()
        $proc.WaitForExit()
    }
    $proc.Dispose()
    $fixture = Get-Item -LiteralPath $profileRoot
    if ($fixture.Parent.FullName -ne $profileParent -or $fixture.Name -notmatch '^be-win-probe-[a-z0-9.]+$' -or $fixture.LinkType) {
        throw "Unexpected probe directory: $profileRoot"
    }
    Remove-Item -LiteralPath $fixture.FullName -Recurse -Force
}
