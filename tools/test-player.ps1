#requires -Version 7.5
# Offline contract checks. All keys are ephemeral, data stays under build/.
$ErrorActionPreference = 'Stop'
$base = [IO.Directory]::CreateDirectory("$PSScriptRoot/../build/player-tests").FullName
$tmp = [IO.Directory]::CreateDirectory("$base/$([guid]::NewGuid().ToString('N'))").FullName
$key = [Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
function Reject([scriptblock]$Action,[string]$Expected) {
    try { & $Action } catch {
        if ($_.Exception.Message -match $Expected) { return }
        throw
    }
    throw "Unexpected success: $Expected"
}
# Model an invalid but correctly signed upstream response independently of publisher preflight.
function Invalid-Release([string]$Kind,[string]$Index,[string]$Ext,[byte[]]$Payload) {
    $id = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($Payload)).ToLowerInvariant()
    $message = "{0}:2:{1}" -f $Kind,$id
    $sig = $key.SignData([Text.Encoding]::ASCII.GetBytes($message),
        [Security.Cryptography.HashAlgorithmName]::SHA256,
        [Security.Cryptography.DSASignatureFormat]::IeeeP1363FixedFieldConcatenation)
    [IO.File]::WriteAllBytes("$feed/$id.$Ext",$Payload)
    [IO.File]::WriteAllText("$feed/$Index",("{0}:{1}" -f $message,[Convert]::ToBase64String($sig)))
}
function Wait-Revision([string]$Path,[string]$Previous) {
    $timer = [Diagnostics.Stopwatch]::StartNew()
    do {
        if ($job.State -in 'Failed','Stopped','Completed') {
            Receive-Job $job
            throw 'Unexpected preview loop exit'
        }
        if (Test-Path -LiteralPath $Path) {
            $current = (Get-FileHash -LiteralPath $Path).Hash
            if ($current -ne $Previous) { return $current }
        }
        Start-Sleep -Milliseconds 100
    } while ($timer.ElapsedMilliseconds -lt 15000)
    throw "No new preview revision for $Path"
}
try {
    $pub = "$tmp/key.der"
    [IO.File]::WriteAllBytes($pub, $key.ExportSubjectPublicKeyInfo())
    $mesh = "$tmp/base.bemesh"
    $source = "$tmp/scene.json"
    $feed = "$tmp/feed"
    $cache = "$tmp/cache"
    $active = "$cache/active.bemesh"
    $update = "$PSScriptRoot/update-player.ps1"
    $publish = "$PSScriptRoot/publish-player.ps1"
    $argsScene = @{ Scene=$true; PublicKey=$pub; Cache=$cache }
    Copy-Item "$PSScriptRoot/../assets/player.scene.json" $source
    $textureSource = "$tmp/detail.json"
    $texture = "$tmp/base.betex"
    Copy-Item "$PSScriptRoot/../assets/player.texture.json" $textureSource
    & "$PSScriptRoot/live-scene.ps1" -Once -Scene $source -Preview $mesh -Texture $textureSource
    $textureHash = (Get-FileHash $texture).Hash
    $raw = [IO.File]::ReadAllBytes($texture)
    if ($raw.Length -ne 268 -or [BitConverter]::ToUInt32($raw,4) -ne 8) { throw 'Unexpected texture dimensions' }
    [IO.File]::WriteAllText($textureSource,'{"format":"be.texture/1","palette":{},"rows":["?"]}')
    Reject { & "$PSScriptRoot/live-scene.ps1" -Once -Scene $source -Preview $mesh -Texture $textureSource } 'Texture import failed'
    if ((Get-FileHash $texture).Hash -ne $textureHash) { throw 'Bad texture replaced preview' }
    # Keep the same watcher alive through an invalid texture, simultaneous scene change and repair.
    $live = "$tmp/preview"
    $previewTexture = "$live/active.betex"
    $previewMesh = "$live/active.bemesh"
    $watchScene = "$tmp/edit.scene.json"
    $watchTexture = "$tmp/edit.texture.json"
    $watchBank = "$tmp/edit.audio.json"
    $watchWav = "$tmp/tap.wav"
    $previewBank = "$live/active.beaudio"
    [IO.File]::WriteAllText($watchBank,'{"format":"be.audio/1","clips":[{"id":1,"wav":"tap.wav"}]}')
    $wave = [Convert]::FromHexString('524946462600000057415645666D7420100000000100010080BB0000007701000200100064617461020000001111')
    [IO.File]::WriteAllBytes($watchWav,$wave)
    Copy-Item $source $watchScene
    Copy-Item "$PSScriptRoot/../assets/player.texture.json" $watchTexture
    $job = Start-ThreadJob -ArgumentList $PSScriptRoot,$watchScene,$watchTexture,$previewMesh,$watchBank -ScriptBlock {
        param($Root,$World,$Image,$Out,$Bank)
        & "$Root/live-scene.ps1" -Scene $World -Texture $Image -Audio $Bank -Preview $Out
    }
    try {
        $initialMesh = Wait-Revision $previewMesh ''
        $initialTexture = Wait-Revision $previewTexture ''
        $initialBank = Wait-Revision $previewBank ''
        [IO.File]::WriteAllText($watchWav,'broken')
        Copy-Item -LiteralPath $textureSource -Destination $watchTexture -Force
        $edit = Get-Content $watchScene -Raw | ConvertFrom-Json
        $edit.nodes[0].rgb = '0000AC'
        $edit | ConvertTo-Json -Depth 8 | Set-Content $watchScene
        $changed = Wait-Revision $previewMesh $initialMesh
        if ((Get-FileHash $previewBank).Hash -ne $initialBank) { throw 'Bad WAV replaced preview' }
        $wave[-1] = 0x22
        [IO.File]::WriteAllBytes($watchWav,$wave)
        $null = Wait-Revision $previewBank $initialBank
        if ([Convert]::ToHexString([IO.File]::ReadAllBytes($previewBank),20,4) -cne '11221122') { throw 'WAV dependency update failed' }
        if ((Get-FileHash $previewTexture).Hash -ne $initialTexture) { throw 'Texture failure replaced existing asset' }
        [IO.File]::WriteAllText("$watchTexture.tmp",'{"format":"be.texture/1","palette":{"b":"32CC44AE"},"rows":["b"]}')
        [IO.File]::Move("$watchTexture.tmp",$watchTexture,$true)
        $null = Wait-Revision $previewTexture $initialTexture
        if ((Get-FileHash $previewMesh).Hash -ne $changed -or
            [Convert]::ToHexString([IO.File]::ReadAllBytes($previewTexture)) -ne '42545831010000000100000032CC44AE') {
            throw 'Independent hot replacement failed'
        }
        'Preview: independent scene and texture updates, failed edit and atomic repair passed'
    } finally {
        Stop-Job -Job $job
        Remove-Job -Job $job
    }
    $hash = (Get-FileHash $mesh).Hash
    if ((Get-Item $mesh).Length -ne 4308) { throw 'Unexpected triangle count' }
    $doc = Get-Content -Raw $source | ConvertFrom-Json
    $doc.nodes[2].id = 1
    $doc | ConvertTo-Json -Depth 8 | Set-Content $source
    Reject { & "$PSScriptRoot/live-scene.ps1" -Once -Scene $source -Preview $mesh } 'duplicate'
    if ((Get-FileHash $mesh).Hash -ne $hash) { throw 'Bad edit replaced preview' }
    & $publish -Signer $key -Version 1 -Mesh $mesh -OutDir $feed
    & $publish -Signer $key -Version 1 -Rgb '000001' -OutDir $feed
    & $update @argsScene -SourceDir $feed
    & $update -SourceDir $feed -PublicKey $pub -Cache $cache
    if ((Get-Content "$cache/active.rgb.txt" -Raw) -cne '1') { throw 'RGB mismatch' }
    $original = [IO.File]::ReadAllText("$feed/scene.txt")
    [IO.File]::WriteAllText("$feed/scene.txt",$original.Replace('BE2:1:', 'BE2:2:'))
    Reject { & $update @argsScene -SourceDir $feed } 'Signature'
    [IO.File]::WriteAllText("$feed/scene.txt",$original)
    Reject { & $publish -Signer $key -Version 1 -Mesh $mesh -OutDir $feed } 'increase'
    $bad = [IO.File]::ReadAllBytes($mesh)
    [BitConverter]::GetBytes([float]::NaN).CopyTo($bad,0)
    [IO.File]::WriteAllBytes("$tmp/bad.bemesh",$bad)
    Reject { & $publish -Signer $key -Version 2 -Mesh "$tmp/bad.bemesh" -OutDir $feed } 'Invalid float'
    Invalid-Release 'BE2' 'scene.txt' 'bemesh' $bad
    Reject { & $update @argsScene -SourceDir $feed } 'Invalid float'
    & $update @argsScene -Offline
    if ((Get-FileHash $active).Hash -ne $hash) { throw 'Cache changed on invalid mesh' }
    foreach ($bad in 'ftp://example.invalid','http://example.invalid?x','http://@example.invalid','http://example.invalid:0') {
        Reject { & $update @argsScene -UpdateUrl $bad } 'HTTPS or explicit HTTP'
    }
    $argsTexture = @{ Texture=$true; PublicKey=$pub; Cache=$cache }
    & $publish -Signer $key -Version 1 -Texture $texture -OutDir $feed
    & $update @argsTexture -SourceDir $feed
    $savedHash = (Get-FileHash "$cache/accepted.be3").Hash
    $broken = [Collections.Generic.List[byte[]]]::new()
    foreach ($offset in 0,4,8) {
        $tampered = $raw.Clone()
        $tampered[$offset] = 0
        $broken.Add($tampered)
    }
    $tampered = $raw.Clone()
    [BitConverter]::GetBytes([uint32]2049).CopyTo($tampered,4)
    $broken.Add($tampered)
    $broken.Add([byte[]]($raw + 0))
    $broken.Add([byte[]]$raw[0..($raw.Length-2)])
    foreach ($badTex in $broken) {
        [IO.File]::WriteAllBytes("$tmp/bad.betex",$badTex)
        Reject { & $publish -Signer $key -Version 2 -Texture "$tmp/bad.betex" -OutDir "$tmp/check" } 'Invalid texture'
        Invalid-Release 'BE3' 'texture.txt' 'betex' $badTex
        Reject { & $update @argsTexture -SourceDir $feed } 'Invalid texture'
        if ((Get-FileHash "$cache/accepted.be3").Hash -ne $savedHash -or
            (Get-FileHash "$cache/active.betex").Hash -ne $textureHash) { throw 'Changed texture after rejection' }
    }
    [IO.File]::WriteAllText("$feed/texture.txt",$original)
    Reject { & $update @argsTexture -SourceDir $feed } 'Invalid manifest'
    [IO.File]::Delete("$cache/active.betex")
    & $update @argsTexture -Offline
    if ((Get-FileHash "$cache/active.betex").Hash -ne $textureHash) { throw 'Offline texture mismatch' }
    $audio = "$tmp/base.beaudio"
    & "$PSScriptRoot/cook-audio.ps1" -OutFile $audio
    $audioHash = (Get-FileHash $audio).Hash
    $argsAudio = @{ Audio=$true; PublicKey=$pub; Cache=$cache }
    & $publish -Signer $key -Version 1 -Audio $audio -OutDir $feed
    & $update @argsAudio -SourceDir $feed
    $floor = (Get-FileHash "$cache/accepted.be5").Hash
    $bank = [IO.File]::ReadAllBytes($audio)
    $second = 20 + 4*[BitConverter]::ToInt32($bank,16)
    foreach ($case in @(@(0,0),@(4,44100),@(8,0),@(8,65),@(12,2),@(16,0),@(16,480001),@($second,1),@($second,65536),@(($second+4),1))) {
        $badBank = $bank.Clone()
        [BitConverter]::GetBytes([int]$case[1]).CopyTo($badBank,$case[0])
        [IO.File]::WriteAllBytes("$tmp/bad.beaudio",$badBank)
        Reject { & $publish -Signer $key -Version 2 -Audio "$tmp/bad.beaudio" -OutDir "$tmp/check" } 'Invalid audio'
        Invalid-Release 'BE5' 'audio.txt' 'beaudio' $badBank
        Reject { & $update @argsAudio -SourceDir $feed } 'Invalid audio'
        if ((Get-FileHash "$cache/accepted.be5").Hash -ne $floor -or
            (Get-FileHash "$cache/active.beaudio").Hash -ne $audioHash) { throw 'Changed audio after rejection' }
    }
    [IO.File]::Delete("$cache/active.beaudio")
    & $update @argsAudio -Offline
    if ((Get-FileHash "$cache/active.beaudio").Hash -ne $audioHash) { throw 'Offline audio mismatch' }
    Reject { & "$PSScriptRoot/pack-ios.ps1" -Bundle -OutFile "$tmp/unconfigured.zip" } 'requires'
    & "$PSScriptRoot/pack-ios.ps1" -Bundle -PublicKey $pub -UpdateUrl 'https://example.invalid/game' -OutFile "$tmp/ios.zip" -Width 1080 -Height 1920 -BaseTexture $texture -BaseAudio $audio
    $archive = [IO.Compression.ZipFile]::OpenRead("$tmp/ios.zip")
    try {
        $names = $archive.Entries.FullName
        foreach ($file in 'project.yml','archive.ps1','Player/Bridge.h','Player/Player.swift','Player/PlayerAudio.swift','Player/Feed.swift','Player/BundleFeed.swift','Player/Player.metal','Player/updates.json') {
            if ($file -cnotin $names) { throw "Missing $file" }
        }
        if ($names -match '\.(html|wasm|js|mjs|der|pfx|pk8)$') { throw 'Unexpected iOS payload' }
        $icons = 'Player/Assets.xcassets/AppIcon.appiconset'
        $reader = [IO.StreamReader]::new($archive.GetEntry('project.yml').Open())
        try {
            $spec=$reader.ReadToEnd()
            if ($spec -notmatch 'ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon' -or
                $spec -notmatch 'UIInterfaceOrientationPortrait' -or $spec -match 'UIInterfaceOrientationLandscape') { throw 'Incorrect iOS profile' }
        } finally { $reader.Dispose() }
        $reader = [IO.StreamReader]::new($archive.GetEntry("$icons/Contents.json").Open())
        try {
            $images=($reader.ReadToEnd() | ConvertFrom-Json).images
            if ($images.Count -ne 1 -or $images[0].size -cne '1024x1024' -or $images[0].filename -cne 'AppIcon.png') { throw 'Incorrect iOS icon catalog' }
        } finally { $reader.Dispose() }
        $stream=$archive.GetEntry("$icons/AppIcon.png").Open()
        try {
            if ((Get-FileHash -InputStream $stream).Hash -ne (Get-FileHash "$PSScriptRoot/../assets/branding/default/apple-1024.png").Hash) { throw 'iOS icon mismatch' }
        } finally { $stream.Dispose() }
        $reader = [IO.StreamReader]::new($archive.GetEntry('Player/updates.json').Open())
        try {
            $conf = $reader.ReadToEnd() | ConvertFrom-Json
            if (!$conf.bundle -or $conf.url -cne 'https://example.invalid/game' -or
                $conf.spki -cne [Convert]::ToBase64String($key.ExportSubjectPublicKeyInfo())) {
                throw 'Incorrect bundle configuration'
            }
        } finally { $reader.Dispose() }
        $stream = $archive.GetEntry('Player/default.betex').Open()
        try {
            if ((Get-FileHash -InputStream $stream).Hash -ne $textureHash) { throw 'iOS texture mismatch' }
        } finally { $stream.Dispose() }
        $stream = $archive.GetEntry('Player/default.beaudio').Open()
        try {
            if ((Get-FileHash -InputStream $stream).Hash -ne $audioHash) { throw 'iOS audio mismatch' }
        } finally { $stream.Dispose() }
    } finally { $archive.Dispose() }
    if (!$IsMacOS) { Reject { & "$PSScriptRoot/ios/archive.ps1" -Team ABCDE12345 } 'macOS' }
    'PASS: scene/texture/audio and last good, BE1/BE2/BE3/BE5 signatures, cache, transport policy and iOS source export'
} finally {
    $key.Dispose()
    $item = Get-Item -LiteralPath $tmp
    if ($item.Parent.FullName -eq $base -and !$item.LinkType -and $item.Name -match '^[a-f0-9]{32}$') {
        Remove-Item -LiteralPath $item.FullName -Recurse -Force
    }
}
