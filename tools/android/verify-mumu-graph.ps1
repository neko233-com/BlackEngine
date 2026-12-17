#requires -Version 7.5
# Two APK profiles of a disposable package share a URL/key and device app data.
param(
    [string]$Manager = 'C:\IDE\Netease\MuMu\nx_main\MuMuManager.exe',
    [ValidateRange(0,999)][int]$Instance = 0,
    [string]$Adb = 'adb.exe'
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot/../..").Path
$evidence = [IO.Directory]::CreateDirectory("$root/build/android-graph").FullName
$fixture = [IO.Directory]::CreateDirectory((Join-Path $evidence ([IO.Path]::GetRandomFileName()))).FullName
& "$PSScriptRoot/tests/graph-fixture.ps1" -Fixture $fixture
$name = 'com.neko233.blackengine.test' + [guid]::NewGuid().ToString('N').Substring(0,10)
$package = "$name.dev"
$component = "$package/com.blackengine.player.PlayerActivity"
$remote = "/sdcard/Android/data/$package/files/feed"
$nightHash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Convert]::FromHexString('3B91FF'))).ToLowerInvariant()
$nightFile = "$nightHash.bechunk"
$audioFile = (Get-FileHash "$fixture/base.beaudio").Hash.ToLowerInvariant() + '.bechunk'
function Send-Root([string]$version) {
    $file = Get-ChildItem "$fixture/$version" -Filter '*.becat'
    Device push $file.FullName "$remote/$($file.Name)"
    Device push "$fixture/$version/bundle.txt" "$remote/bundle.tmp"
    Device shell mv "$remote/bundle.tmp" "$remote/bundle.txt"
}
function Check-Image([string]$Previous, [string]$Current, [bool]$ShouldChange) {
    Capture $Current
    $changed = (Get-FileHash "$out/$Previous.png").Hash -ne (Get-FileHash "$out/$Current.png").Hash
    if ($changed -ne $ShouldChange) { throw "Unexpected GPU comparison: $Previous vs $Current" }
}
$installed = $false
try {
    foreach ($profile in 'quiet','default') {
        $out = [IO.Directory]::CreateDirectory("$evidence/$profile").FullName
        $quiet = $profile -eq 'quiet'
        $group = if ($quiet) { 'quiet' } else { '' }
        $first = if ($quiet) { 'quiet' } else { 'main' }
        $second = if ($quiet) { 'quiet' } else { 'night' }
        $count = if ($quiet) { 3 } else { 4 }
        $sound1 = if ($quiet) { 'none' } else { '1' }
        $sound2 = if ($quiet) { 'none' } else { '2' }
        & "$root/tools/pack-apk.wang.ps1" -Package $name -OutDir $out -PublicKey "$fixture/public.der" -DevelopmentFeed -Bundle -AssetGroup $group
        & "$PSScriptRoot/verify-mumu.ps1" -Manager $Manager -Instance $Instance -Adb $Adb -Package $package -Apk "$out/blackengine-game-dev.apk" -EvidenceDir $out
        . "$PSScriptRoot/tests/mumu-helpers.ps1"
        $installed = $true
        $appPid = $report.processId
        if ($report.frames -match 'BE4 (active|restored)') { throw 'Cross-profile cache reuse' }
        Wait-Log 'BE4 rejected update: FileNotFoundException'
        Device shell mkdir -p $remote
        foreach ($file in Get-ChildItem "$fixture/chunks" -Filter '*.bechunk') {
            if ($file.Name -eq $nightFile -or ($quiet -and $file.Name -eq $audioFile)) { continue }
            Device push $file.FullName "$remote/$($file.Name)"
        }
        Send-Root v1
        Wait-Log "BE4 transfer v1 reused=0 fetched=$count group=$first"
        Wait-Log "BE4 active v1 triangles=32 tint=$([int]0xF45B40) texture=8x8 .* audio=$sound1 group=$first"
        Pause-TestPlayer
        if (!$quiet) { Wait-Log 'AudioTrack v1 cue=1 frames=5952 completed=5952' }
        Capture 'v1'
        [IO.File]::WriteAllBytes("$fixture/bad",[byte[]](0,0,0))
        Device push "$fixture/bad" "$remote/$nightFile"
        Send-Root v2
        Wait-Log 'BE4 rejected update: SecurityException'
        Check-Image 'v1' 'corrupt' $false
        Device push "$fixture/chunks/$nightFile" "$remote/$nightFile"
        Wait-Log "BE4 transfer v2 reused=$($count-1) fetched=1 group=$second"
        Wait-Log "BE4 active v2 triangles=32 tint=$([int]0x3B91FF) texture=8x8 .* audio=$sound2 group=$second"
        Start-Sleep -Milliseconds 150
        Check-Image 'v1' 'v2' $true
        if ($quiet) {
            Send-Root missing
            Wait-Log 'BE4 rejected update: IllegalArgumentException: missing or incomplete package'
            Send-Root legacy
            Wait-Log 'BE4 rejected update: IllegalArgumentException: legacy catalog'
        }
        Send-Root malformed
        Wait-Log 'BE4 rejected update: IllegalArgumentException: graph reference'
        Check-Image 'v2' 'retained' $false
        if ((Device shell pidof $package) -ne $appPid) { throw 'Process restarted during graph activation' }
        $live = Device logcat -d "--pid=$appPid" -s 'BlackEngine:I' | Tee-Object -FilePath "$out/live.log"
        if (($quiet -and ($live -match 'AudioTrack v')) -or ($live -match 'BE4 transfer v3')) {
            throw 'Unselected audio played or invalid metadata reached chunk loading'
        }
        Device shell mv $remote "$remote.$profile"
        Restart-TestPlayer
        Wait-Log 'BE4 restored v2'
        Wait-Log 'BE4 rejected update: FileNotFoundException'
        Wait-Log "BE4 active v2 triangles=32 .* audio=$sound2 group=$second"
        if (!$quiet) {
            Invoke-TestInput keyevent KEYCODE_2
            Wait-Log 'AudioTrack v2 cue=2 frames=7296 completed=7296'
        }
        Capture 'offline'
        Device logcat -d "--pid=$appPid" -s 'BlackEngine:I' | Set-Content "$out/offline.log" -Encoding utf8NoBOM
        "BPK2 $profile verified: initial chunks=$count, update fetched=1, offline=$second"
    }
} finally {
    if ($installed) { Device uninstall $package }
}
