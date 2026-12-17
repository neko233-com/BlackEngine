#requires -Version 7.5
# Real APK and native Android controls; no patched activity, synthetic Wang state or code feed.
param(
    [string]$Manager='C:\IDE\Netease\MuMu\nx_main\MuMuManager.exe',
    [ValidateRange(0,999)][int]$Instance=0,
    [string]$Adb='adb.exe'
)
$ErrorActionPreference='Stop'
$root=(Resolve-Path "$PSScriptRoot/../..").Path
$out=[IO.Directory]::CreateDirectory("$root/build/android-skills/$([guid]::NewGuid().ToString('N'))").FullName
"Evidence: $out"
$project="$out/Skills"
& "$root/tools/new-skill-game.ps1" -Project $project > "$out/create.log"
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

# The same press/release pairs occur several times. Consume strictly ordered
# edges from one PID, never accepting an earlier match as evidence of a new cast.
function Next-Pose([int]$buttons,[double]$x=0,[double]$z=0,[int]$score=0,[switch]$Moving) {
    $deadline=[datetime]::UtcNow.AddSeconds(6)
    do {
        $lines=Device logcat -d "--pid=$appPid" -s 'BlackEngine:I'
        $lines | Set-Content -LiteralPath "$out/touch.log"
        $states=@($lines -cmatch 'BlackEngine: Wang game ')
        if ($states.Count -gt $cursor.index) {
            $line=$states[$cursor.index++]
            if ($line -cnotmatch "Wang game v0 steps=(\d+) buttons=$buttons x=([-0-9.]+) z=([-0-9.]+) score=$score targets=3 hidden=(true|false) camera=0\.0 frame=(\d+)") {
                throw "Expected buttons=$buttons score=$score; got: $line"
            }
            $pose=@{step=[long]$Matches[1];x=[double]$Matches[2];z=[double]$Matches[3];frame=[long]$Matches[5]}
            if ($pose.step -le $cursor.step -or $pose.frame -le $cursor.frame -or
                ($Matches[4] -eq 'true') -ne ($score -eq 1) -or
                (!$Moving -and ([Math]::Abs($pose.x-$x) -gt 0.001 -or [Math]::Abs($pose.z-$z) -gt 0.001))) {
                throw "Unexpected skill pose: $line"
            }
            $cursor.step=$pose.step
            $cursor.frame=$pose.frame
            return $pose
        }
        Start-Sleep -Milliseconds 60
    } while ([datetime]::UtcNow -lt $deadline)
    throw "Missing buttons=$buttons at edge $($cursor.index); see touch.log"
}

# The 3D pose log omits Y. Track the robot's white helmet, not the gold
# crystals or the controls. Coordinates are in a 420-unit short-edge viewport.
function Measure-Helmet([string]$name,[double]$x=0) {
    $image=[Drawing.Bitmap]::FromFile("$out/$name.png")
    try {
        if ($image.Width -ne $w -or $image.Height -ne $h) { throw 'MuMu viewport changed' }
        $count=0
        $sum=0
        foreach ($dx in -11..11) {
            foreach ($dy in -94..-7) {
                $p=$image.GetPixel([int]($w*.5+($x*46.5+$dx)*$unit),[int]($h*.5+$dy*$unit))
                if ($p.B -gt 148 -and $p.R -gt 135 -and $p.B -ge $p.R) { $count++; $sum+=$dy }
            }
        }
        if ($count -lt 60) { throw "Robot not found at x=$x in $name.png" }
        $samples[$name]=@{x=$x;count=$count;y=$sum/$count}
        $samples | ConvertTo-Json | Set-Content -LiteralPath "$out/pixels.json"
    } finally { $image.Dispose() }
}
function Assert-Focus {
    $focus=Device shell dumpsys window | Select-String 'mCurrentFocus='
    if (!($focus -match [regex]::Escape($component))) { throw 'Skill game lost focus' }
}
function Reset-Skills {
    Invoke-TestInput tap ([int]($w-45*$unit)) ([int](30*$unit))
    $null=Next-Pose 128
    $null=Next-Pose 0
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
    if (!($launch -match 'Status: ok') -or !$appPid) { throw 'Cannot restart skill player' }
    Wait-Log 'Wang AOT tick=24 frame='
    $cursor=@{index=0;step=-1;frame=-1}
    $samples=[ordered]@{}
    if ((Next-Pose 0).step -ne 0) { throw 'Missing initial state' }
    Capture spawn
    Measure-Helmet spawn
    $castX=[int]($w-62*$unit)
    $castY=[int]($h-65*$unit)

    # Keep the screenshot on the same device-side command as the tap; a host
    # logcat round trip can miss a 20-tick jump on busy machines.
    Assert-Focus
    & $Adb -s $serial exec-out "input tap $castX $castY && sleep 0.11 && screencap -p" > "$out/jump.png"
    if ($LASTEXITCODE) { throw 'Tap and jump screenshot failed' }
    $tap=Next-Pose 64
    $release=Next-Pose 0
    if ($release.step-$tap.step -gt 8) { throw 'Cast was not a short tap' }
    Measure-Helmet jump
    Start-Sleep -Milliseconds 550
    Capture landed
    Measure-Helmet landed
    if ($samples.spawn.y-$samples.jump.y -lt 9 -or $samples.landed.y-$samples.jump.y -lt 9 -or
        [Math]::Abs($samples.landed.y-$samples.spawn.y) -gt 7) { throw 'Missing jump or landing; see pixels.json' }

    Invoke-TestInput swipe $castX $castY $castX $castY 800
    $hold=Next-Pose 64
    $dash=Next-Pose 0 1.92
    if ($dash.step-$hold.step -lt 24) { throw 'Cast was not held for a full charge' }
    Start-Sleep -Milliseconds 400
    Capture dash
    Measure-Helmet dash 1.92

    # No implicit pickup on arrival. The next press must collect the crystal.
    Invoke-TestInput tap $castX $castY
    $null=Next-Pose 64 1.92 0 1
    $null=Next-Pose 0 1.92 0 1
    Start-Sleep -Milliseconds 550
    Capture collected
    Measure-Helmet collected 1.92
    Reset-Skills
    Capture reset
    Measure-Helmet reset

    # Two short stick strokes and a button tap, with separate release frames.
    # Check displacement relative to actual stick motion, not a guessed tick count.
    $sx=[int]($w*.15)
    $sy=[int]($h*.65)
    $endX=[int]($sx+70*$unit)
    $endY=[int]($sy+70*$unit)
    Assert-Focus
    Device shell "input swipe $sx $sy $sx $endY 70 && sleep 0.05 && input swipe $sx $sy $endX $sy 70 && sleep 0.05 && input tap $castX $castY"
    $down=Next-Pose 8 -Moving
    $afterDown=Next-Pose 0 -Moving
    $right=Next-Pose 2 -Moving
    $before=Next-Pose 0 -Moving
    if ($down.z -le 0 -or $afterDown.x -ne 0 -or $right.x -le 0 -or $before.z -ne $afterDown.z -or
        $before.x -gt 0.7) { throw 'Invalid stick trajectory before combo' }
    $combo=Next-Pose 64 ($before.x+2.4) $before.z
    $null=Next-Pose 0 $combo.x $combo.z
    if ($combo.step-$down.step -gt 30) { throw 'Gesture exceeded the combo window' }
    Start-Sleep -Milliseconds 500
    Capture combo
    Measure-Helmet combo $combo.x
    Reset-Skills
    if ((Device shell pidof $package) -ne $appPid) { throw 'Player process changed during the touch test' }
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
"MuMu skills touch + GPU probe passed: $package, PID $appPid; temporary app removed."
