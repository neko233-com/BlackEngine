#requires -Version 7.5
# Same embedded key as both feeds. A cold offline night must still start at 30, not embedded 10.
param(
    [string]$Manager = 'C:\IDE\Netease\MuMu\nx_main\MuMuManager.exe',
    [ValidateRange(0,999)][int]$Instance = 0,
    [string]$Adb = 'adb.exe'
)
$ErrorActionPreference='Stop'
$root = (Resolve-Path "$PSScriptRoot/../..").Path
$evidence = [IO.Directory]::CreateDirectory("$root/build/android-behavior").FullName
$fixture = [IO.Directory]::CreateDirectory((Join-Path $evidence ([IO.Path]::GetRandomFileName()))).FullName
& "$PSScriptRoot/tests/behavior-fixture.ps1" -Fixture $fixture
$stage = [IO.Directory]::CreateDirectory("$fixture/player").FullName
Copy-Item -LiteralPath "$root/wang.toml" -Destination $stage
Copy-Item -LiteralPath "$root/src" -Destination $stage -Recurse
$doc = & "$root/tools/read-scene.ps1" -Scene "$root/assets/behavior.scene.json"
$rows = foreach ($value in $doc.behavior) { "    words.Push($([int]$value).0);" }
$scene="$stage/src/player_scene.wang"
(Get-Content -LiteralPath $scene -Raw).Replace('    return words;', ($rows -join [char]10) + [char]10 + '    return words;') |
    Set-Content -LiteralPath $scene -Encoding utf8NoBOM
function Send-Root([string]$Version) {
    Device push "$source/$Version.txt" "$remote/root.tmp"
    Device shell mv "$remote/root.tmp" "$remote/$index"
}
function Compare-Image([string]$Previous,[string]$Next,[bool]$Changed) {
    Start-Sleep -Milliseconds 150
    Capture $Next
    if (((Get-FileHash "$out/$Previous.png").Hash -ne (Get-FileHash "$out/$Next.png").Hash) -ne $Changed) {
        throw "Unexpected comparison $Previous vs $Next"
    }
}
foreach ($mode in 'bundle','independent') {
    $out = [IO.Directory]::CreateDirectory("$evidence/$mode").FullName
    $name = 'com.neko233.blackengine.test' + [guid]::NewGuid().ToString('N').Substring(0,10)
    $package = "$name.dev"
    $component = "$package/com.blackengine.player.PlayerActivity"
    $remote = "/sdcard/Android/data/$package/files/feed"
    $bundle = $mode -eq 'bundle'
    $source = if ($bundle) { "$fixture/feed" } else { "$fixture/single" }
    $index = if ($bundle) { 'bundle.txt' } else { 'scene.txt' }
    & "$root/tools/pack-apk.wang.ps1" -Entry "$stage/src/player_geometry.wang" -Package $name -OutDir $out -PublicKey "$fixture/public.der" -DevelopmentFeed -Bundle:$bundle
    & "$PSScriptRoot/verify-mumu.ps1" -Manager $Manager -Instance $Instance -Adb $Adb -Package $package -Apk "$out/blackengine-game-dev.apk" -EvidenceDir $out
    . "$PSScriptRoot/tests/mumu-helpers.ps1"
    try {
        $appPid = $report.processId
        Wait-Log 'Behavior initial id=10 age=0 phase=0'
        Device shell mkdir -p $remote
        foreach ($file in Get-ChildItem "$source" -File | Where-Object Extension -In '.becat','.bechunk','.bemesh','.rgb','.betex','.beaudio') {
            Device push $file.FullName "$remote/$($file.Name)"
        }
        Send-Root main
        Wait-Log 'BE4 active v1 triangles=32|BE2 active version=1 triangles=32'
        Capture 'idle'
        Invoke-TestInput tap 300 300
        Wait-Log "Behavior primary id=20 age=0 phase=[0-9]+ rgb=$([int]0x34D399) lift=350 paused=false"
        Compare-Image 'idle' 'primary' $true
        Send-Root night
        Wait-Log 'BE4 active v2 triangles=32|BE2 active version=2 triangles=32'
        if ($bundle) { Wait-Log 'BE4 transfer v2 reused=3 fetched=1 group=night' }
        Wait-Log "Behavior retained id=20 .* rgb=$([int]0xA855F7) lift=700 paused=false"
        $lines = Device logcat -d "--pid=$appPid" -s 'BlackEngine:I'
        $before = ($lines | Select-String 'Behavior before id=20 (age=[0-9]+ phase=[0-9]+)').Matches[0].Groups[1].Value
        $after = ($lines | Select-String 'Behavior retained id=20 (age=[0-9]+ phase=[0-9]+)').Matches[0].Groups[1].Value
        if (!$before -or $before -ne $after -or $after -notmatch '^age=[1-9][0-9]* phase=([0-9]+)$') { throw 'Cursor migration mismatch' }
        $phase=$Matches[1]
        Compare-Image 'primary' 'night' $true
        if (!$bundle) {
            foreach ($file in 'manifest.txt','texture.txt','audio.txt') { Device push "$source/$file" "$remote/$file" }
            foreach ($kind in 'BE1','BE3','BE5') { Wait-Log "$kind verified cache version=1" }
        }
        foreach ($bad in 'target','deadline','padding') {
            Send-Root $bad
            Wait-Log "IllegalArgumentException: behavior $bad"
        }
        if ($bundle) { Compare-Image 'night' 'retained' $false }
        Invoke-TestInput swipe 300 300 300 300 750
        Wait-Log "Behavior secondary id=30 age=0 phase=$phase rgb=$([int]0xFBBF24) lift=1000 paused=false"
        Wait-Log 'AudioTrack v[12] cue=2 frames=7296 completed=7296'
        Compare-Image 'night' 'secondary' $true
        Wait-Log 'Behavior timer id=10 .* lift=0 paused=false'
        Compare-Image 'secondary' 'timer' $true
        if ((Device shell pidof $package) -ne $appPid) { throw 'Process restarted during behavior update' }
        Device logcat -d "--pid=$appPid" -s 'BlackEngine:I' | Set-Content "$out/live.log" -Encoding utf8NoBOM
        Device shell mv $remote "$remote.offline"
        Restart-TestPlayer
        Wait-Log 'BE4 restored v2|BE2 verified cache version=2'
        Wait-Log 'Behavior initial id=30 age=0 phase=0'
        Wait-Log 'BE4 active v2 triangles=32|BE2 active version=2 triangles=32'
        Wait-Log 'BE4 rejected update: FileNotFoundException|BE2 update unavailable; keeping v2: FileNotFoundException'
        Capture 'offline'
        Wait-Log 'Behavior timer id=10'
        Device logcat -d "--pid=$appPid" -s 'BlackEngine:I' | Set-Content "$out/offline.log" -Encoding utf8NoBOM
        "Behavior $mode verified: migrated $after and restored state 30 offline"
    } finally {
        Device uninstall $package
    }
}
