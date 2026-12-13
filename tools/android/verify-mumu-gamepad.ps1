#requires -Version 7.5
# ADB gamepad and joystick events in an isolated package; this is not a physical controller test.
param(
    [ValidateSet('demo2d','demo3d')][string]$Profile='demo2d',
    [string]$Manager='C:\IDE\Netease\MuMu\nx_main\MuMuManager.exe',
    [ValidateRange(0,999)][int]$Instance=0,
    [string]$Adb='adb.exe',
    [switch]$Custom, [switch]$Keyboard
)
$ErrorActionPreference='Stop'
$root=(Resolve-Path "$PSScriptRoot/../..").Path
$info=(& $Manager info -v $Instance | Out-String) | ConvertFrom-Json
if ($LASTEXITCODE -or $info.index -ne $Instance -or !$info.is_android_started -or
    $info.adb_host_ip -ne '127.0.0.1' -or !$info.adb_port) { throw 'Start the selected MuMu instance first' }
$serial="127.0.0.1:$($info.adb_port)"
& $Adb connect $serial
if ($LASTEXITCODE) { throw 'MuMu ADB connection failed' }
$id=[guid]::NewGuid().ToString('N')
$out=[IO.Directory]::CreateDirectory("$root/build/android-gamepads/$id/$Profile").FullName
"Evidence: $out"
$package='com.neko233.padprobe.p'+$id.Substring(0,24)
$component="$package/com.blackengine.player.PlayerActivity"
$sprites=$Profile -eq 'demo2d'
$project="$out/Gamepad"
& "$root/tools/templates.ps1" -Action Create -Id $Profile -ScenePreset gameplay -Project $project -ApplicationId $package > "$out/project.json"
if ($LASTEXITCODE) {throw "Cannot stage $Profile template"}
if ($Custom) {
    '{"format":"be.gamepad/1","left":2,"right":0,"down":10,"south":0,"east":64,"lt":16,"rs":32,"rt":24}' |
        Set-Content -LiteralPath "$project/gamepad.settings.json" -Encoding utf8NoBOM
}
if ($Keyboard) {
    $map=[ordered]@{format='be.keyboard/1'; KeyA=0; KeyJ=1; KeyK=18; KeyL=64; ArrowLeft=32}
    if ($sprites) { $map.Digit3=0; $map.Numpad3=0 } else { $map.Space=0 }
    $map | ConvertTo-Json -Compress | Set-Content -LiteralPath "$project/keyboard.settings.json" -Encoding utf8NoBOM
}
$bindings=& "$root/tools/keyboard-map.ps1" -Project $project -Sprites:$sprites
& "$root/tools/player.ps1" android -Project $project -OutDir $out *> "$out/build.log"
$apk="$out/blackengine-game.apk"
$found=& $Adb -s $serial shell pm list packages $package
if ($found -or $LASTEXITCODE) { throw 'Expected unused temporary app ID' }
& $Adb -s $serial install -R $apk
if ($LASTEXITCODE) { throw 'Temporary app did not install' }
$logger=$null
try {
    & "$PSScriptRoot/verify-mumu.ps1" -Manager $Manager -Instance $Instance -Adb $Adb -Package $package -Apk $apk -Installed -EvidenceDir $out -Game -Sprites:$sprites -KeyboardMap $bindings > "$out/verify.log"
    . "$PSScriptRoot/tests/mumu-helpers.ps1"
    $appPid=$report.processId
    # The full player build includes audio; ignore verify-mumu's keyboard cue probes.
    # The emulator may rotate its shared ring in seconds. Keep a PID-filtered
    # stream from here onward; a shrinking logcat -d snapshot loses edges.
    $logFile=Join-Path $out 'live.log'
    $logger=Start-Process -WindowStyle Hidden -PassThru -FilePath $Adb -ArgumentList @(
        '-s',$serial,'logcat',"--pid=$appPid",'-s','BlackEngine:I') -RedirectStandardOutput $logFile -RedirectStandardError "$out/logcat.err"
    $baseline=0
    function PadLines {
        if ($logger.HasExited) { throw 'MuMu test log stream stopped' }
        Get-Content -LiteralPath $logFile | Where-Object { $_ -match 'Wang game v0 steps=.* frame=\d+' } | Select-Object -Skip $baseline
    }
    Start-Sleep -Milliseconds 500
    function Wait-Pad([int]$Buttons,[string]$Pattern='') {
        $deadline=[datetime]::UtcNow.AddSeconds(4)
        do {
            if ((PadLines) -match "buttons=$Buttons $Pattern") { return }
            Start-Sleep -Milliseconds 100
        } while ([datetime]::UtcNow -lt $deadline)
        throw "Missing buttons=$Buttons $Pattern"
    }
    $baseline=@(PadLines).Count
    if ($Custom) {
        Invoke-TestInput gamepad keyevent --duration 150 KEYCODE_DPAD_RIGHT
        Invoke-TestInput gamepad keyevent --duration 150 KEYCODE_BUTTON_A
        Start-Sleep -Milliseconds 150
        if ((PadLines) -match 'buttons=[1-9]') { throw 'Unbound buttons generated input' }
    }
    Invoke-TestInput gamepad keyevent --duration 550 ($Custom ? 'KEYCODE_DPAD_LEFT' : 'KEYCODE_DPAD_RIGHT')
    Wait-Pad 2
    Invoke-TestInput gamepad keyevent --duration 250 ($Custom ? 'KEYCODE_BUTTON_B' : 'KEYCODE_BUTTON_A')
    Wait-Pad 64
    if (!$sprites) { Wait-Pad 64 '.* score=1 targets=3 hidden=true' }
    Capture 'action'
    Invoke-TestInput gamepad keyevent ($Custom ? 'KEYCODE_BUTTON_L2' : 'KEYCODE_BUTTON_X')
    Wait-Pad 16
    Invoke-TestInput gamepad keyevent ($Custom ? 'KEYCODE_BUTTON_THUMBR' : 'KEYCODE_BUTTON_R1')
    Wait-Pad 32
    if ($Custom) {
        Invoke-TestInput gamepad keyevent KEYCODE_BUTTON_R2
        Wait-Pad 24
    }
    Invoke-TestInput gamepad keyevent KEYCODE_BUTTON_START
    Invoke-TestInput gamepad keyevent KEYCODE_BUTTON_SELECT
    if ((PadLines) -match 'buttons=128 ') { throw 'Unexpected single-button reset' }
    Invoke-TestInput gamepad keycombination -t 350 KEYCODE_BUTTON_START KEYCODE_BUTTON_SELECT
    Wait-Pad 128
    $down=$Custom ? 10 : 8
    Invoke-TestInput joystick motionevent MOVE 0 0.30
    if ((PadLines) -match "buttons=$down ") { throw 'Joystick dead band activated' }
    Invoke-TestInput joystick motionevent MOVE 0 0.35
    Wait-Pad $down
    Invoke-TestInput joystick motionevent MOVE 0 0.30
    Invoke-TestInput keyboard keyevent ($Keyboard ? 'KEYCODE_J' : 'KEYCODE_A')
    Wait-Pad ($down -bor 1)
    Invoke-TestInput joystick motionevent MOVE 0 0.25
    Start-Sleep -Milliseconds 200
    $states=@(PadLines | ForEach-Object {
        if ($_ -match 'Wang game v0 steps=(\d+) buttons=(\d+) x=([0-9.-]+) [yz]=([0-9.-]+)') {
            [ordered]@{steps=[int]$Matches[1]; buttons=[int]$Matches[2]; x=[double]$Matches[3]; depth=[double]$Matches[4]}
        }
    })
    $states | ConvertTo-Json | Set-Content "$out/buttons.json"
    $spawn=$sprites ? 64 : 0
    if ($states[-1].buttons -or $states[-1].depth -le $spawn) { throw 'Joystick did not move and release' }
    if (!($states | Where-Object { $_.buttons -eq 64 -and $_.x -gt $spawn })) { throw 'D-pad failed to move game' }
    foreach ($once in $(if ($sprites) { 64 };128)) {
        $ids=@(for ($i=0;$i -lt $states.Count;$i++) { if ($states[$i].buttons -eq $once) { $i } })
        if ($ids.Count -ne 1) {throw "Expected one press: $once"}
        $press=$states[$ids[0]]
        $release=$states[$ids[0]+1]
        if ($release.buttons -or $release.steps-$press.steps -gt 8) {throw "Held controller command repeated: $once"}
        if ($once -eq 128 -and ($press.x -ne $spawn -or $press.depth -ne $spawn)) { throw 'Game did not reset' }
    }

    Capture 'joystick'
    if ($Custom) {
        # The same Android key code goes through two distinct binding paths.
        Invoke-TestInput gamepad keyevent --duration 150 KEYCODE_DPAD_UP_LEFT
        Wait-Pad 6
        Invoke-TestInput keyboard keyevent --duration 150 KEYCODE_DPAD_UP_LEFT
        Wait-Pad ($Keyboard ? 36 : 5)
    }
    # Require fresh samples from this app after each transition. The primary
    # action and reset probe above must not satisfy any keyboard assertions.
    function Verify-Keys([string]$code,[int]$first,[int]$held) {
        $before=@(PadLines).Count
        Invoke-TestInput keyboard keyevent --duration 450 $code
        Start-Sleep -Milliseconds 350
        $after=@(PadLines | Select-Object -Skip $before | ForEach-Object {
            if ($_ -match 'buttons=(\d+) ') { [int]$Matches[1] }
        })
        "$code first=$first held=$held observed=$($after -join ',')" | Tee-Object -Append "$out/keyboard.log"
        $nonzero=@($after | Where-Object { $_ -ne 0 })
        if (!$first) {
            if ($nonzero.Count) { throw "Unbound key emitted input: $code" }
            return
        }
        if (!$nonzero.Count -or $nonzero[0] -ne $first -or $after[-1] -ne 0) { throw "Wrong press or release: $code" }
        if ($held -and $held -notin $nonzero) { throw "Missing held state: $code" }
        foreach ($mask in ($nonzero | Select-Object -Skip 1)) {
            if ($mask -ne $held) { throw "Repeated or wrong action: $code" }
        }
    }
    if ($Keyboard) {
        Verify-Keys KEYCODE_A 0 0
        Verify-Keys KEYCODE_J 1 1
        Verify-Keys KEYCODE_K 18 ($sprites ? 2 : 18)
        Verify-Keys KEYCODE_DPAD_LEFT 32 ($sprites ? 0 : 32)
        Verify-Keys KEYCODE_L 64 ($sprites ? 0 : 64)
    } else {
        Verify-Keys KEYCODE_A 1 1
        Verify-Keys KEYCODE_DPAD_LEFT 1 1
        if ($sprites) { Verify-Keys KEYCODE_NUMPAD_1 16 0 }
        else { Verify-Keys KEYCODE_Q 16 16 }
    }
    Verify-Keys KEYCODE_R 128 0
    Capture 'keyboard'
    if ((Device shell pidof $package) -ne $appPid) { throw 'Unexpected process restart' }
    "MuMu ADB gamepad $Profile custom=$Custom keyboard=$Keyboard passed, same PID $appPid"
} finally {
    try {
        if ($logger -and !$logger.HasExited) { $logger.Kill(); $logger.WaitForExit() }
    } finally {
        & $Adb -s $serial uninstall $package
        if ($LASTEXITCODE) { throw "Uninstall failed: $package" }
    }
}
