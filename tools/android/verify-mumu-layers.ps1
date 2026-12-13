#requires -Version 7.5
# Local feed and isolated test package only. No release credentials or system audio changes.
param(
    [string]$Manager = 'C:\IDE\Netease\MuMu\nx_main\MuMuManager.exe',
    [ValidateRange(0,999)][int]$Instance = 0,
    [string]$Adb = 'adb.exe',
    [string]$Jdk = $env:JAVA_HOME
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot/../..").Path
$out = [IO.Directory]::CreateDirectory("$root/build/android-layers").FullName
$fixture = [IO.Directory]::CreateDirectory((Join-Path $out ([IO.Path]::GetRandomFileName()))).FullName
& "$PSScriptRoot/tests/layer-fixture.ps1" -Fixture $fixture
$name = 'com.neko233.blackengine.test' + [guid]::NewGuid().ToString('N').Substring(0,10)
$package = "$name.dev"
$component = "$package/com.blackengine.player.PlayerActivity"
$remote = "/sdcard/Android/data/$package/files/feed"
& "$root/tools/pack-apk.wang.ps1" -Package $name -OutDir $out -PublicKey "$fixture/public.der" -DevelopmentFeed -Bundle
& "$PSScriptRoot/verify-mumu.ps1" -Manager $Manager -Instance $Instance -Adb $Adb -Package $package -Apk "$out/blackengine-game-dev.apk" -EvidenceDir $out
. "$PSScriptRoot/tests/mumu-helpers.ps1"
function Send-Root([string]$Version) {
    Device push "$fixture/$Version.txt" "$remote/bundle.tmp"
    Device shell mv "$remote/bundle.tmp" "$remote/bundle.txt"
}
try {
    $appPid = $report.processId
    Device shell mkdir -p $remote
    foreach ($file in Get-ChildItem "$fixture/feed" -File | Where-Object Extension -In '.becat','.bechunk') {
        Device push $file.FullName "$remote/$($file.Name)"
    }
    Send-Root main
    Wait-Log 'BE4 transfer v1 reused=0 fetched=4 group=main'
    Wait-Log 'BE4 active v1 triangles=32 .* audio=1 group=main layers=2'
    Pause-TestPlayer
    Capture 'main'
    Send-Root night
    Wait-Log 'BE4 transfer v2 reused=3 fetched=1 group=night'
    Wait-Log 'BE4 active v2 triangles=32 .* audio=2 group=night layers=2'
    Start-Sleep -Milliseconds 250
    Capture 'night'
    & "$Jdk/bin/java.exe" --source 17 "$PSScriptRoot/tests/LayerPixels.java" "$fixture/scene.bemesh" "$out/main.png" "$out/night.png" |
        Tee-Object -FilePath "$out/pixels.log"
    if ($LASTEXITCODE) { throw 'Layer isolation did not match the projected triangles' }
    Send-Root mismatch
    Wait-Log 'BE4 rejected update: IllegalArgumentException: missing material layer'
    Send-Root malformed
    Wait-Log 'BE4 rejected update: IllegalArgumentException: texture dimensions'
    Send-Root mixed
    Wait-Log 'BE4 rejected update: IllegalArgumentException: inconsistent triangle binding'
    Capture 'retained'
    if ((Get-FileHash "$out/night.png").Hash -ne (Get-FileHash "$out/retained.png").Hash) { throw 'Rejected resource altered display' }
    if ((Device shell pidof $package) -ne $appPid) { throw 'Process restarted during swap' }
    Device logcat -d "--pid=$appPid" -s 'BlackEngine:I' | Set-Content "$out/live.log" -Encoding utf8NoBOM
    Device shell mv $remote "$remote.offline"
    Restart-TestPlayer
    Wait-Log 'BE4 restored v2'
    Wait-Log 'BE4 rejected update: FileNotFoundException'
    Wait-Log 'BE4 active v2 triangles=32 .* audio=2 group=night layers=2'
    Invoke-TestInput keyevent KEYCODE_2
    Wait-Log 'AudioTrack v2 cue=2 frames=7296 completed=7296'
    Capture 'offline'
    Device logcat -d "--pid=$appPid" -s 'BlackEngine:I' | Set-Content "$out/offline.log" -Encoding utf8NoBOM
    'Layered array upload, projected pixel isolation, atomic rejection and cold recovery passed'
} finally {
    Device uninstall $package
}
