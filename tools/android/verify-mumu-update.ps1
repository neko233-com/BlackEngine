#requires -Version 7.4
# Isolated, locally signed test variant. The production APK has no local feed.
param(
    [string]$Manager = 'C:\IDE\Netease\MuMu\nx_main\MuMuManager.exe',
    [ValidateRange(0,999)][int]$Instance = 0,
    [string]$Adb = 'adb.exe'
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$out = (New-Item "$root/build/android-update" -ItemType Directory -Force).FullName
$fixture = [IO.Directory]::CreateDirectory((Join-Path $out ([IO.Path]::GetRandomFileName()))).FullName
$name = 'com.neko233.blackengine.test' + [guid]::NewGuid().ToString('N').Substring(0,10)
$package = "$name.dev"
$component = "$package/com.blackengine.player.PlayerActivity"
$remote = "/sdcard/Android/data/$package/files/feed"
$scene = Get-Content -LiteralPath "$root/assets/player.scene.json" -Raw | ConvertFrom-Json
$scene.nodes = $scene.nodes[0..2]
$scene.nodes[2].mesh = 'cube'
$scene.nodes[2].rgb = 'A661EE'
$scene | ConvertTo-Json -Depth 8 | Set-Content "$fixture/modified.json" -Encoding utf8NoBOM
& "$root/tools/cook-scene.ps1" -Scene "$fixture/modified.json" -OutFile "$fixture/modified.bemesh"
# Alpha zero is a no-op; a high-contrast checker must affect only the rotating model.
[IO.File]::WriteAllBytes("$fixture/transparent.betex", [byte[]](66,84,88,49,1,0,0,0,1,0,0,0,0,0,0,0))
[IO.File]::WriteAllBytes("$fixture/white.betex", [byte[]](66,84,88,49,1,0,0,0,1,0,0,0,255,255,255,255))
$tex = [IO.BinaryWriter]::new([IO.File]::Create("$fixture/detail.betex"))
try {
    $tex.Write([Text.Encoding]::ASCII.GetBytes('BTX1'))
    $tex.Write([int]16)
    $tex.Write([int]16)
    for ($y=0; $y -lt 16; $y++) {
        for ($x=0; $x -lt 16; $x++) {
            if ((($x -shr 2) + ($y -shr 2)) % 2) { $tex.Write([byte[]](18,40,60,255)) }
            else { $tex.Write([byte[]](255,255,255,0)) }
        }
    }
} finally { $tex.Dispose() }
& "$PSScriptRoot/tests/audio-fixture.ps1" -Fixture $fixture
$signer = [Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
try {
    [IO.File]::WriteAllBytes("$fixture/public.der",$signer.ExportSubjectPublicKeyInfo())
    & "$root/tools/publish-player.ps1" -Signer $signer -Version 1 -Rgb 2CE3FF -OutDir "$fixture/feed"
    & "$root/tools/publish-player.ps1" -Signer $signer -Version 1 -Mesh "$fixture/modified.bemesh" -OutDir "$fixture/feed"
    & "$root/tools/publish-player.ps1" -Signer $signer -Version 2 -Mesh "$fixture/modified.bemesh" -OutDir "$fixture/broken"
    & "$root/tools/publish-player.ps1" -Signer $signer -Version 1 -Texture "$fixture/transparent.betex" -OutDir "$fixture/v1"
    & "$root/tools/publish-player.ps1" -Signer $signer -Version 2 -Texture "$fixture/detail.betex" -OutDir "$fixture/v2"
    & "$root/tools/publish-player.ps1" -Signer $signer -Version 3 -Texture "$fixture/detail.betex" -OutDir "$fixture/broken"
    & "$root/tools/publish-player.ps1" -Signer $signer -Version 1 -Audio "$fixture/long.beaudio" -OutDir "$fixture/v1"
    & "$root/tools/publish-player.ps1" -Signer $signer -Version 2 -Audio "$fixture/sound.beaudio" -OutDir "$fixture/v2"
    & "$root/tools/publish-player.ps1" -Signer $signer -Version 3 -Audio "$fixture/base.beaudio" -OutDir "$fixture/broken"
    # Array slot 1 is unchanged. Slot 2 has opaque black pixels but no independent scene may depend on it.
    $src = [IO.File]::ReadAllBytes("$fixture/detail.betex")
    $array = [byte[]]::new(12 + 16 * 16 * 8)
    ([byte[]](66,84,88,50,16,0,16,0,2,0,0,0)).CopyTo($array,0)
    [Array]::Copy($src,12,$array,12,$src.Length-12)
    for ($i=$src.Length+3; $i -lt $array.Length; $i+=4) { $array[$i]=255 }
    [IO.File]::WriteAllBytes("$fixture/array.betex",$array)
    & "$root/tools/publish-player.ps1" -Signer $signer -Version 4 -Texture "$fixture/array.betex" -OutDir "$fixture/array"
    $multi = [IO.File]::ReadAllBytes("$fixture/modified.bemesh")
    foreach ($lane in 31,42,53) { [BitConverter]::GetBytes([single]264).CopyTo($multi,$lane * 4) }
    $hash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($multi)).ToLowerInvariant()
    $prefix = "BE2:3:$hash"
    $sig = $signer.SignData([Text.Encoding]::ASCII.GetBytes($prefix),'SHA256',[Security.Cryptography.DSASignatureFormat]::IeeeP1363FixedFieldConcatenation)
    [IO.File]::WriteAllText("$fixture/array/scene.txt",$prefix + ':' + [Convert]::ToBase64String($sig))
    [IO.File]::WriteAllBytes("$fixture/array/$hash.bemesh",$multi)
} finally { $signer.Dispose() }
$badAudio = (Get-ChildItem -LiteralPath "$fixture/broken" -Filter '*.beaudio').FullName
$bytes = [IO.File]::ReadAllBytes($badAudio)
$bytes[24] = $bytes[24] -bxor 1
[IO.File]::WriteAllBytes($badAudio, $bytes)
$badTex = (Get-ChildItem -LiteralPath "$fixture/broken" -Filter '*.betex').FullName
$bytes = [IO.File]::ReadAllBytes($badTex)
$bytes[12] = $bytes[12] -bxor 1
[IO.File]::WriteAllBytes($badTex, $bytes)
$bad = (Get-ChildItem -LiteralPath "$fixture/broken" -Filter '*.bemesh').FullName
$bytes = [IO.File]::ReadAllBytes($bad)
$bytes[0] = $bytes[0] -bxor 1
[IO.File]::WriteAllBytes($bad, $bytes)
& "$root/tools/pack-apk.wang.ps1" -Package $name -OutDir $out -BaseTexture "$fixture/white.betex" -PublicKey "$fixture/public.der" -DevelopmentFeed
& "$PSScriptRoot/verify-mumu.ps1" -Manager $Manager -Instance $Instance -Adb $Adb -Package $package -Apk "$out/blackengine-game-dev.apk" -EvidenceDir $out
. "$PSScriptRoot/tests/mumu-helpers.ps1"
function Send-Texture([string]$version) {
    $tex = Get-ChildItem -LiteralPath "$fixture/$version" -Filter "*.betex"
    Device push $tex.FullName "$remote/$($tex.Name)"
    Device push "$fixture/$version/texture.txt" "$remote/texture.txt"
}
function Send-Audio([string]$version) {
    $bank = Get-ChildItem -LiteralPath "$fixture/$version" -Filter "*.beaudio"
    Device push $bank.FullName "$remote/$($bank.Name)"
    Device push "$fixture/$version/audio.txt" "$remote/audio.txt"
}
try {
    $appPid = $report.processId
    Device shell mkdir -p $remote
    foreach ($file in Get-ChildItem "$fixture/feed" -File | Where-Object Extension -In '.bemesh','.rgb','.txt' | Sort-Object Extension) {
        Device push $file.FullName "$remote/$($file.Name)"
    }
    Wait-Log 'BE1 verified cache version=1'
    Wait-Log 'BE2 active version=1 triangles=26 frame=[1-9]'
    if ((Device shell pidof $package) -ne $appPid) { throw 'Process restarted during BE2 swap' }
    # Pause only the animation so pixel hashes distinguish texture swaps from movement.
    Pause-TestPlayer
    Send-Audio 'v1'
    Wait-Log 'BE5 active version=1 cues=1 frame=[1-9]'
    Invoke-TestInput keyevent KEYCODE_2
    Invoke-TestInput keyevent KEYCODE_SPACE
    Wait-Log 'AudioTrack v1 cue=1 frames=288000 head=[1-9]'
    Send-Audio 'v2'
    Wait-Log 'BE5 active version=2 cues=2 frame=[1-9]'
    Invoke-TestInput keyevent KEYCODE_SPACE
    Wait-Log 'AudioTrack v2 cue=1 frames=72000 head=[1-9]'
    Wait-Log 'AudioTrack v1 cue=1 frames=288000 completed=288000'
    $sequence = (Device logcat -d "--pid=$appPid" -s 'BlackEngine:I') -join [char]10
    if ($sequence -match 'AudioTrack v1 cue=2' -or $sequence -notmatch '(?s)AudioTrack v1 cue=1 .*?head=[1-9].*?BE5 active version=2.*?AudioTrack v2 cue=1 .*?head=[1-9].*?AudioTrack v1 cue=1 frames=288000 completed=288000') {
        throw 'Missing silent absent cue or old-voice retention'
    }
    Device push "$fixture/v1/audio.txt" "$remote/audio.txt"
    Wait-Log 'BE5 stale v1; keeping v2'
    Device push "$fixture/feed/scene.txt" "$remote/audio.txt"
    Wait-Log 'BE5 update unavailable; keeping v2: IllegalArgumentException'
    Send-Audio 'broken'
    Wait-Log 'BE5 update unavailable; keeping v2: SecurityException'
    Invoke-TestInput swipe 300 300 300 300 800
    Wait-Log 'AudioTrack v2 cue=2 frames=9600 completed=9600'
    Capture 'updated'
    Send-Texture 'v1'
    Wait-Log 'BE3 active version=1 size=1x1 frame=[1-9]'
    Capture 'transparent'
    if ((Get-FileHash "$out/updated.png").Hash -ne (Get-FileHash "$out/transparent.png").Hash) {
        throw 'Alpha-zero texture changed the paused frame'
    }
    Send-Texture 'v2'
    Wait-Log "BE3 active version=2 size=16x16 frame=[1-9][0-9]* scene=1 tint=$([int]0x2CE3FF)"
    Capture 'textured'
    if ((Get-FileHash "$out/textured.png").Hash -eq (Get-FileHash "$out/transparent.png").Hash) {
        throw 'Texture upload did not affect the paused frame'
    }
    Device push "$fixture/v1/texture.txt" "$remote/texture.txt"
    Wait-Log 'BE3 stale v1; keeping v2'
    Device push "$fixture/feed/scene.txt" "$remote/texture.txt"
    Wait-Log 'BE3 update unavailable; keeping v2: IllegalArgumentException'
    Send-Texture 'broken'
    Wait-Log 'BE3 update unavailable; keeping v2: SecurityException'
    Capture 'retained'
    if ((Get-FileHash "$out/textured.png").Hash -ne (Get-FileHash "$out/retained.png").Hash) {
        throw 'Rejected texture replaced the previous frame'
    }
    if ((Device shell pidof $package) -ne $appPid) { throw 'Process restarted during BE3 swap' }
    Device push $bad "$remote/$([IO.Path]::GetFileName($bad))"
    Device push "$fixture/broken/scene.txt" "$remote/scene.txt"
    Wait-Log 'BE2 update unavailable; keeping v1: SecurityException'
    Send-Texture 'array'
    Wait-Log 'BE3 active version=4 size=16x16 .* layers=2'
    Device push "$fixture/array/$hash.bemesh" "$remote/$hash.bemesh"
    Device push "$fixture/array/scene.txt" "$remote/scene.txt"
    Wait-Log 'BE2 update unavailable; keeping v1: IllegalArgumentException'
    Capture 'array'
    if ((Get-FileHash "$out/textured.png").Hash -ne (Get-FileHash "$out/array.png").Hash) {
        throw 'Unreferenced array layer or invalid scene changed rendering'
    }
    Invoke-TestInput keyevent KEYCODE_SPACE
    Invoke-TestInput keyevent KEYCODE_HOME
    Wait-Log 'AudioTrack suspended released=1'
    Device logcat -d "--pid=$appPid" -s 'BlackEngine:I' | Tee-Object -FilePath "$out/live.log"
    Device shell am force-stop $package
    Device shell mv $remote "$remote.offline"
    Device shell am start -W -n $component
    $appPid = Device shell pidof $package
    Wait-Log 'BE1 verified cache version=1'
    Wait-Log 'BE2 active version=1 triangles=26'
    Wait-Log 'BE2 update unavailable; keeping v1: FileNotFoundException'
    Wait-Log 'BE3 active version=4 size=16x16 .* layers=2'
    Wait-Log 'BE3 update unavailable; keeping v4: FileNotFoundException'
    Wait-Log 'BE5 active version=2 cues=2'
    Wait-Log 'BE5 update unavailable; keeping v2: FileNotFoundException'
    Invoke-TestInput keyevent KEYCODE_SPACE
    Wait-Log 'AudioTrack v2 cue=1 frames=72000 completed=72000'
    Capture 'offline'
    Device logcat -d "--pid=$appPid" -s 'BlackEngine:I' | Tee-Object -FilePath "$out/offline.log"
    'BE1 + BE2 + BE3 + BE5 MuMu live swap, damaged asset rejection and offline restart passed'
} finally {
    # Only the fresh test package generated above; never touch the installed game.
    Device uninstall $package
}
