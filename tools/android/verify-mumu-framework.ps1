#requires -Version 7.5
# End-to-end probe for the copied Framework233 module, not a modified player or a BE development feed.
param(
    [string]$Manager='C:\IDE\Netease\MuMu\nx_main\MuMuManager.exe',
    [ValidateRange(0,999)][int]$Instance=0,
    [string]$Adb='adb.exe'
)
$ErrorActionPreference='Stop'
$root=(Resolve-Path "$PSScriptRoot/../..").Path
$out=[IO.Directory]::CreateDirectory("$root/build/android-framework/$([guid]::NewGuid().ToString('N'))").FullName
"Evidence: $out"
$project="$out/Island"
& "$root/tools/new-framework-game.ps1" -Project $project -Template demo3d > "$out/create.log"
$package=(& "$root/tools/player-identity.ps1" -Project $project -RequireGraph).applicationId
if ($package -cnotmatch '\Acom\.neko233\.games\.g[a-f0-9]{24}\z') { throw 'Expected a fresh template applicationId' }
$component="$package/com.blackengine.player.PlayerActivity"
& "$root/tools/player.ps1" android -Project $project -OutDir "$out/apk" > "$out/build.log"
$apk="$out/apk/blackengine-game.apk"
$sha=(Get-FileHash -LiteralPath $apk).Hash

function Instance-Info {
    $info=& $Manager info -v $Instance | ConvertFrom-Json
    if ($LASTEXITCODE -or $info.error_code -ne 0 -or $info.index -ne $Instance) { throw 'MuMu instance unavailable' }
    return $info
}
function MuMu-Serial {
    $info=Instance-Info
    if (!$info.is_android_started -or $info.adb_host_ip -ne '127.0.0.1' -or !$info.adb_port) { throw 'MuMu ADB not ready' }
    return "127.0.0.1:$($info.adb_port)"
}
if (!(Instance-Info).is_process_started) {
    & $Manager control -v $Instance launch
    if ($LASTEXITCODE) { throw 'MuMu launch failed' }
}
$deadline=[datetime]::UtcNow.AddSeconds(100)
while (!(Instance-Info).is_android_started -and [datetime]::UtcNow -lt $deadline) { Start-Sleep 2 }
$target=MuMu-Serial
& $Adb connect $target
if ($LASTEXITCODE) { throw 'MuMu connection failed' }
function Target-Adb {
    $result=& $Adb -s $target @args
    if ($LASTEXITCODE) { throw "MuMu ADB failed: $($args[0])" }
    return $result
}
if ((Target-Adb shell getprop sys.boot_completed) -ne '1' -or (Target-Adb shell pm list packages -u $package)) {
    throw 'Device not ready or temporary package already exists'
}

# Sample the playfield, not the touch indicators. The demo camera projects X=±3.1 at ±144/420.
function Measure-Pose([string]$name) {
    Start-Sleep -Milliseconds 250
    Capture $name
    $image=[Drawing.Bitmap]::FromFile("$out/$name.png")
    try {
        if ($image.Width -ne $w -or $image.Height -ne $h) { throw 'MuMu viewport changed' }
        $pixels=[ordered]@{}
        foreach ($x in -144,0,144) {
            $count=0
            foreach ($dx in -8..8) {
                foreach ($dy in -36..-16) {
                    $p=$image.GetPixel([int]($w*.5+($x+$dx)*$unit),[int]($h*.5+$dy*$unit))
                    if ($p.R -gt 135) { $count++ }
                }
            }
            $pixels["$x"]=$count
        }
        return $pixels
    } finally { $image.Dispose() }
}

# -R refuses to replace an app even if another install raced the preflight.
if (!((Target-Adb install -R $apk) -match '^Success')) { throw 'Temporary APK install failed' }
try {
    & "$PSScriptRoot/verify-mumu.ps1" -Manager $Manager -Instance $Instance -Adb $Adb -Package $package -Apk $apk -EvidenceDir $out -Game -Installed > "$out/verify.log"
    . "$PSScriptRoot/tests/mumu-helpers.ps1"
    if ($serial -ne $target -or $report.package -cne $package -or $report.installedSha256 -ne $sha) {
        throw 'Unexpected MuMu install or verification target'
    }
    $size=$report.frames | Select-String 'size=(\d+)x(\d+)$' | Select-Object -Last 1
    if (!$size) { throw 'Missing GPU viewport' }
    $w=[int]$size.Matches[0].Groups[1].Value
    $h=[int]$size.Matches[0].Groups[2].Value
    $unit=[Math]::Min($w,$h)/420

    # Start after the standard verifier's audio key events, keeping a single PID for all touch tests.
    $launch=Device shell am start -W -S -n $component --ez beProbe true
    $appPid=Device shell pidof $package
    if (!($launch -match 'Status: ok') -or !$appPid) { throw 'Cannot restart framework player' }
    Wait-Log 'Wang game v0 steps=0 buttons=0 x=0\.0 z=0\.0 score=0 targets=3 hidden=false'
    Wait-Log 'Wang AOT tick=24 frame='
    $samples=[ordered]@{}
    $samples.spawn=Measure-Pose spawn
    $y=[int]($h*.70)
    Invoke-TestInput swipe ([int]($w*.10)) $y ([int]($w*.38)) $y 1500
    Wait-Log 'Wang game v0 .*buttons=2 '
    Wait-Log 'Wang game v0 .*buttons=0 x=-3\.1 z=0\.0 score=0 targets=3 hidden=false'
    $samples.left=Measure-Pose left
    Invoke-TestInput swipe ([int]($w*.38)) $y ([int]($w*.10)) $y 2800
    Wait-Log 'Wang game v0 .*buttons=1 '
    Wait-Log 'Wang game v0 .*buttons=0 x=3\.1 z=0\.0 score=0 targets=3 hidden=false'
    $samples.right=Measure-Pose right
    Invoke-TestInput tap ([int]($w*.83)) ([int]($h*.60))
    Wait-Log 'Wang game v0 .*buttons=64 x=3\.1 z=0\.0 score=1 targets=3 hidden=true'
    Wait-Log 'Wang game v0 .*buttons=0 x=3\.1 z=0\.0 score=1 targets=3 hidden=true'
    $samples.collected=Measure-Pose collected
    Invoke-TestInput tap ([int]($w-45*$unit)) ([int](30*$unit))
    Wait-Log 'Wang game v0 .*buttons=128 x=0\.0 z=0\.0 score=0 targets=3 hidden=false'
    $samples.reset=Measure-Pose reset
    Device logcat -d "--pid=$appPid" -s 'BlackEngine:I' | Set-Content "$out/touch.log"
    if ((Device shell pidof $package) -ne $appPid) { throw 'Player process changed during the touch test' }
    $samples | ConvertTo-Json | Set-Content "$out/pixels.json"
    $expected=@{spawn=0;left=-144;right=144;collected=144;reset=0}
    foreach ($name in $samples.Keys) {
        foreach ($x in $samples[$name].Keys) {
            $count=$samples[$name][$x]
            if ([int]$x -eq $expected[$name]) {
                if ($count -lt 40) { throw "Missing robot at $x in $name" }
            } elseif ($count -gt 10) { throw "Unexpected robot at $x in $name" }
        }
    }
} finally {
    if ($target -ne (MuMu-Serial)) { throw 'MuMu target changed; refusing cleanup' }
    $path=Target-Adb shell pm path $package
    if ($path -cnotmatch '^package:(/data/app/[-a-zA-Z0-9_./=~]+/base\.apk)$' -or
        ((Target-Adb shell sha256sum $Matches[1]) -split '\s+')[0] -ne $sha) {
        throw 'Temporary APK identity changed; refusing cleanup'
    }
    if (!((Target-Adb uninstall $package) -match '^Success') -or (Target-Adb shell pm list packages $package)) {
        throw "Failed to remove $package"
    }
}
"MuMu framework touch + GPU probe passed: $package, PID $appPid; temporary app removed."
