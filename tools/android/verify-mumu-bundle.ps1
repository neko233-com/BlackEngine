#requires -Version 7.4
# Isolated, locally signed test variant. The production APK has no local feed.
param(
    [string]$Manager = 'C:\IDE\Netease\MuMu\nx_main\MuMuManager.exe',
    [ValidateRange(0,999)][int]$Instance = 0,
    [string]$Adb = 'adb.exe'
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$out = (New-Item "$root/build/android-bundle" -ItemType Directory -Force).FullName
$fixture = [IO.Directory]::CreateDirectory((Join-Path $out ([IO.Path]::GetRandomFileName()))).FullName
$name = 'com.neko233.blackengine.test' + [guid]::NewGuid().ToString('N').Substring(0,10)
$package = "$name.dev"
$component = "$package/com.blackengine.player.PlayerActivity"
$remote = "/sdcard/Android/data/$package/files/feed"
& "$PSScriptRoot/tests/bundle-fixture.ps1" -Fixture $fixture
& "$root/tools/pack-apk.wang.ps1" -Package $name -OutDir $out -BaseTexture "$fixture/base.betex" -BaseAudio "$fixture/base.beaudio" -PublicKey "$fixture/public.der" -DevelopmentFeed -Bundle
& "$PSScriptRoot/verify-mumu.ps1" -Manager $Manager -Instance $Instance -Adb $Adb -Package $package -Apk "$out/blackengine-game-dev.apk" -EvidenceDir $out
. "$PSScriptRoot/tests/mumu-helpers.ps1"
function Send-Generation([string]$version, [string]$omit = '') {
    foreach ($file in Get-ChildItem "$fixture/$version" -File | Where-Object Extension -In '.becat','.bechunk') {
        if ($file.Name -ne $omit) { Device push $file.FullName "$remote/$($file.Name)" }
    }
    Device push "$fixture/$version/bundle.txt" "$remote/bundle.txt"
}
try {
    $appPid = $report.processId
    Device shell mkdir -p $remote
    Send-Generation 'v1'
    Wait-Log "BE4 active v1 triangles=32 tint=$([int]0xB0FF55) texture=8x8 frame=[1-9]"
    Pause-TestPlayer
    Capture 'v1'
    $last = Get-ChildItem "$fixture/v2" -Filter '*.bechunk' | Where-Object Length -eq 64284
    if (!$last) { throw 'Missing test remainder' }
    Send-Generation 'v2' $last.Name
    Wait-Log 'BE4 transfer v2 reused=0 fetched=5'
    Capture 'interrupted'
    if ((Get-FileHash "$out/v1.png").Hash -ne (Get-FileHash "$out/interrupted.png").Hash) {
        throw 'Unfinished generation changed the frame'
    }
    Device logcat -d "--pid=$appPid" -s 'BlackEngine:I' | Tee-Object -FilePath "$out/interrupted.log"
    # Earlier chunks no longer exist at origin. Missing remainder is the ONLY chunk available on retry.
    foreach ($file in Get-ChildItem "$fixture/v2" -Filter '*.bechunk') {
        if ($file.Name -ne $last.Name) { Device shell mv "$remote/$($file.Name)" "$remote/$($file.Name).hidden" }
    }
    Restart-TestPlayer
    Wait-Log 'BE4 restored v1'
    Wait-Log 'BE4 active v1 triangles=32 .* audio=0'
    Invoke-TestInput keyevent KEYCODE_SPACE
    Wait-Log 'AudioTrack v0 cue=1 frames=5952 completed=5952'
    Wait-Log 'BE4 transfer v2 reused=5 fetched=0'
    Device push $last.FullName "$remote/$($last.Name)"
    Wait-Log 'BE4 transfer v2 reused=5 fetched=1'
    Wait-Log "BE4 active v2 triangles=26 tint=$([int]0x2CE3FF) texture=256x256 frame=[1-9]"
    if ((Device shell pidof $package) -ne $appPid) { throw 'Process restarted during atomic swap' }
    Pause-TestPlayer
    Wait-Log 'AudioTrack v2 cue=1 frames=72000 head=[1-9]'
    Capture 'v2'
    Send-Generation 'malformed'
    Wait-Log 'BE4 rejected update: IllegalArgumentException'
    Invoke-TestInput swipe 300 300 300 300 800
    Wait-Log 'AudioTrack v2 cue=2 frames=9600 completed=9600'
    Send-Generation 'broken'
    Wait-Log 'BE4 rejected update: SecurityException'
    Send-Generation 'held'
    Wait-Log 'BE4 ineligible v4'
    Capture 'retained'
    if ((Get-FileHash "$out/v2.png").Hash -ne (Get-FileHash "$out/retained.png").Hash) {
        throw 'Invalid or ineligible generation altered the frame'
    }
    Device logcat -d "--pid=$appPid" -s 'BlackEngine:I' | Tee-Object -FilePath "$out/live.log"
    Device shell mv $remote "$remote.offline"
    Restart-TestPlayer
    Wait-Log 'BE4 restored v2'
    Wait-Log 'BE4 rejected update: FileNotFoundException'
    Wait-Log 'BE4 active v2 triangles=26'
    Invoke-TestInput keyevent KEYCODE_2
    Wait-Log 'AudioTrack v2 cue=2 frames=9600 completed=9600'
    Capture 'offline'
    Device logcat -d "--pid=$appPid" -s 'BlackEngine:I' | Tee-Object -FilePath "$out/offline.log"
    Device shell mkdir -p $remote
    Send-Generation 'rollback'
    Wait-Log 'BE4 active v5 triangles=32 .* audio=0'
    Invoke-TestInput keyevent KEYCODE_2
    Wait-Log 'AudioTrack v0 cue=2 frames=7296 completed=7296'
    Device logcat -d "--pid=$appPid" -s 'BlackEngine:I' | Tee-Object -FilePath "$out/rollback.log"
    'BE4 resume after restart, atomic GPU/audio swap, invalid bytes, invalid bank, rollout, offline and baseline rollback passed'
} finally {
    Device uninstall $package
}
