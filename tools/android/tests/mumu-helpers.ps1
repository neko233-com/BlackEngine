$report = Get-Content -LiteralPath "$out/report.json" -Raw | ConvertFrom-Json
$serial = $report.device
function Device {
    $result = & $Adb -s $serial @args
    if ($LASTEXITCODE) { throw "ADB failed: $($args -join ' ')" }
    return $result
}
function Wait-Log([string]$needle, [int]$timeoutSeconds=20) {
    $deadline = [datetime]::UtcNow.AddSeconds($timeoutSeconds)
    do {
        $lines = Device logcat -d "--pid=$appPid" -s 'BlackEngine:I'
        if ($lines -match $needle) { return }
        Start-Sleep -Milliseconds 500
    } while ([datetime]::UtcNow -lt $deadline)
    throw "MuMu did not log $needle : $lines"
}
function Capture([string]$file) {
    $focus = Device shell dumpsys window | Select-String 'mCurrentFocus='
    if (!($focus -match [regex]::Escape($component))) { throw 'Test app lost focus' }
    & $Adb -s $serial exec-out screencap -p > "$out/$file.png"
    if ($LASTEXITCODE) { throw 'Screenshot capture failed' }
}
function Restart-TestPlayer {
    Device shell am force-stop $package
    Device shell am start -W -n $component
    $script:appPid = Device shell pidof $package
    if (!$script:appPid) { throw 'Test player exited on launch' }
}
function Invoke-TestInput {
    $focus = Device shell dumpsys window | Select-String 'mCurrentFocus='
    if (!($focus -match [regex]::Escape($component))) { throw 'Test app lost focus before pause' }
    Device shell input @args
}
function Pause-TestPlayer {
    Invoke-TestInput tap 300 300
    Wait-Log 'Tap paused=true'
    Start-Sleep -Milliseconds 500
}
