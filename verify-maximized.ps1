#requires -Version 7.5
# Validate an actual delivered executable: no smoke flag, test-only entry point or UI automation by title.
param([string]$AppDir="$PSScriptRoot/dist",[string]$Engine="$PSScriptRoot/../BlackEngine")
$ErrorActionPreference='Stop'
if (!$IsWindows) {throw 'Windows required'}
$exe=(Get-Item -LiteralPath "$AppDir/BlackEngine-Editor.exe").FullName
$Engine=(Get-Item -LiteralPath $Engine).FullName
$hash=(Get-FileHash -LiteralPath $exe).Hash
$id=[guid]::NewGuid().ToString('N')
$out=[IO.Directory]::CreateDirectory("$PSScriptRoot/build/maximized-$id").FullName
"Evidence: $out"
$project="$out/Maximized"
& "$Engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $project > "$out/template.json"
if ($LASTEXITCODE) {throw 'Cannot create temporary gameplay project'}
# Windows API declarations in the test process only. Do not attach to the
# target's input queue, install hooks or change desktop/process-wide scaling.
if (!('BEWindowTest' -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using System.Text;
public static class BEWindowTest {
    [StructLayout(LayoutKind.Sequential)] public struct Rect { public int left,top,right,bottom; }
    [StructLayout(LayoutKind.Sequential)] public struct Point { public int x,y; }
    [StructLayout(LayoutKind.Sequential)] public struct MonitorInfo {
        public int cbSize; public Rect bounds,work; public int flags;
    }
    [DllImport("user32")] public static extern IntPtr SetThreadDpiAwarenessContext(IntPtr value);
    [DllImport("user32")] public static extern IntPtr GetWindowDpiAwarenessContext(IntPtr h);
    [DllImport("user32")] public static extern int GetAwarenessFromDpiAwarenessContext(IntPtr value);
    [DllImport("user32")] public static extern uint GetDpiForWindow(IntPtr h);
    [DllImport("user32")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32")] public static extern int GetClassNameW(IntPtr h, [MarshalAs(UnmanagedType.LPWStr)] StringBuilder name, int n);
    [DllImport("user32")] public static extern bool IsZoomed(IntPtr h);
    [DllImport("user32")] public static extern bool IsIconic(IntPtr h);
    [DllImport("user32")] public static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32")] public static extern bool IsWindowEnabled(IntPtr h);
    [DllImport("user32")] public static extern bool GetClientRect(IntPtr h, out Rect r);
    [DllImport("user32")] public static extern bool ClientToScreen(IntPtr h, ref Point p);
    [DllImport("user32")] public static extern IntPtr MonitorFromWindow(IntPtr h, uint flags);
    [DllImport("user32")] public static extern bool GetMonitorInfoW(IntPtr m, ref MonitorInfo info);
    [DllImport("user32")] public static extern bool PostMessageW(IntPtr h, uint msg, IntPtr wp, IntPtr lp);
    [DllImport("user32")] public static extern IntPtr SendMessageTimeoutW(IntPtr h, uint msg, IntPtr wp, IntPtr lp, uint flags, uint ms, out IntPtr result);
}
"@
}
function Test-Owner([IntPtr]$Handle) {
    if (!$Handle -or $app.HasExited) {return $false}
    [uint32]$owner=0
    $class=[Text.StringBuilder]::new(64)
    return [BEWindowTest]::GetWindowThreadProcessId($Handle,[ref]$owner) -ne 0 -and $owner -eq $app.Id -and
        [BEWindowTest]::GetClassNameW($Handle,$class,$class.Capacity) -gt 0 -and $class.ToString() -ceq 'WangGpuDesktop'
}
function Send-Command([int]$Command) {
    if (!(Test-Owner $hwnd) -or ![BEWindowTest]::PostMessageW($hwnd,0x112,$Command,0)) {
        throw "Cannot post WM_SYSCOMMAND $Command to owned editor"
    }
}
function Get-State([string]$Phase,[bool]$Zoomed) {
    $deadline=[datetime]::UtcNow.AddSeconds(15)
    $stable=''
    do {
        Start-Sleep -Milliseconds 130
        if (!(Test-Owner $hwnd)) {throw "Lost $Phase editor window"}
        if ([BEWindowTest]::IsZoomed($hwnd) -ne $Zoomed -or [BEWindowTest]::IsIconic($hwnd) -or
            ![BEWindowTest]::IsWindowEnabled($hwnd) -or ![BEWindowTest]::IsWindowVisible($hwnd)) { continue }
        $client=[BEWindowTest+Rect]::new()
        $point=[BEWindowTest+Point]::new()
        $info=[BEWindowTest+MonitorInfo]::new()
        $info.cbSize=40
        $monitor=[BEWindowTest]::MonitorFromWindow($hwnd,0)
        if (!$monitor -or ![BEWindowTest]::GetMonitorInfoW($monitor,[ref]$info) -or
            ![BEWindowTest]::GetClientRect($hwnd,[ref]$client) -or ![BEWindowTest]::ClientToScreen($hwnd,[ref]$point)) {
            throw "Cannot measure $Phase window"
        }
        $w=$client.right; $h=$client.bottom
        $x=$point.x; $y=$point.y
        $result=[IntPtr]::Zero
        # A synchronous WM_NCHITTEST at client center must return HTCLIENT. No mouse is moved.
        $center=(($x+($w -shr 1)) -band 65535) -bor ((($y+($h -shr 1)) -band 65535) -shl 16)
        if (![BEWindowTest]::SendMessageTimeoutW($hwnd,0x84,0,$center,3,1000,[ref]$result) -or $result.ToInt64() -ne 1) { continue }
        $key="$x/$y/$w/$h"
        if ($key -ne $stable) { $stable=$key; continue }
        $awareness=[BEWindowTest]::GetAwarenessFromDpiAwarenessContext([BEWindowTest]::GetWindowDpiAwarenessContext($hwnd))
        $dpi=[BEWindowTest]::GetDpiForWindow($hwnd)
        if ($awareness -notin 1,2 -or $dpi -le 0) {throw 'Editor window is not DPI-aware'}
        $work=$info.work
        $mw=$work.right-$work.left; $mh=$work.bottom-$work.top
        $dx=[Math]::Abs($x-$work.left); $dy=$y-$work.top
        $slack=[Math]::Ceiling(12*$dpi/96)
        if ($w -lt 1110 -or $h -lt 683 -or $mw -gt ($info.bounds.right-$info.bounds.left) -or $mh -gt ($info.bounds.bottom-$info.bounds.top)) {
            throw "Insufficient usable workspace $w x $h on $mw x $mh"
        }
        if ($Zoomed -and ($dx -gt $slack -or [Math]::Abs($x+$w-$work.right) -gt $slack -or
            [Math]::Abs($y+$h-$work.bottom) -gt $slack -or $dy -lt 0 -or $dy -gt 96*$dpi/96)) {
            throw "Maximized client $key inconsistent with work area $mw x $mh"
        }
        return [ordered]@{phase=$Phase;isZoomed=[BEWindowTest]::IsZoomed($hwnd);client=@($x,$y,$w,$h)
            dpi=$dpi;awareness=($awareness -eq 2 ? 'per-monitor' : 'system');hitTest=$result.ToInt64()
            monitor=@($info.bounds.left,$info.bounds.top,$info.bounds.right,$info.bounds.bottom)
            workArea=@($work.left,$work.top,$work.right,$work.bottom)}
    } while ([datetime]::UtcNow -lt $deadline)
    throw "Timed out waiting for $Phase state (IsZoomed=$([BEWindowTest]::IsZoomed($hwnd)))"
}
$si=[Diagnostics.ProcessStartInfo]::new($exe)
$si.UseShellExecute=$false
# Verify the release itself, not a console binary masked by the launcher.
& "$PSScriptRoot/tools/native-editor.ps1" -Verify $exe
$si.CreateNoWindow=$false
$si.WorkingDirectory=$out
$si.Environment['LOCALAPPDATA']=[IO.Directory]::CreateDirectory("$out/local").FullName
foreach ($arg in '--project',$project,'--engine',$Engine) { $si.ArgumentList.Add($arg) }
$report=[ordered]@{exe=$exe;sha256=$hash;subsystem='WindowsGui';pid=0;stages=@();passed=$false}
$previous=[BEWindowTest]::SetThreadDpiAwarenessContext([IntPtr](-4))
if (!$previous) { throw 'Cannot measure in physical pixels' }
$app=$null
$hwnd=[IntPtr]::Zero
try {
    $app=[Diagnostics.Process]::Start($si)
    $report.pid=$app.Id
    $deadline=[datetime]::UtcNow.AddSeconds(30)
    do {
        Start-Sleep -Milliseconds 110
        $app.Refresh()
        if ($app.HasExited) {throw "Editor exited early: $($app.ExitCode)"}
        $hwnd=$app.MainWindowHandle
    } while (!(Test-Owner $hwnd) -and [datetime]::UtcNow -lt $deadline)
    if (!(Test-Owner $hwnd)) {throw 'No owned editor window'}
    # Run the console probe in a separate process, never detach the user's shell.
    & "$PSHOME/pwsh.exe" -NoProfile -NonInteractive -File "$PSScriptRoot/tests/assert-no-console.ps1" -Owner $app.Id
    if ($LASTEXITCODE -or !(Test-Owner $hwnd)) {throw 'Could not verify console-free Editor startup'}
    $report.consoleAttached=$false
    $initial=Get-State 'initial' $true
    $report.stages+=$initial
    Send-Command 0xf120
    $normal=Get-State 'restored' $false
    $report.stages+=$normal
    if ($initial.client[2] -eq $normal.client[2] -and $initial.client[3] -eq $normal.client[3]) {throw 'Restore did not resize'}
    Send-Command 0xf030
    $again=Get-State 'remaximized' $true
    $report.stages+=$again
    if (($initial.client -join ',') -ne ($again.client -join ',')) {throw 'Re-maximize did not recover the original monitor bounds'}
    if (!(Test-Owner $hwnd) -or ![BEWindowTest]::PostMessageW($hwnd,16,0,0) -or !$app.WaitForExit(10000) -or $app.ExitCode) {throw 'Editor failed graceful shutdown'}
    if ((Get-FileHash -LiteralPath $exe).Hash -cne $hash) {throw 'Editor binary changed during verification'}
    $report.passed=$true
} finally {
    [void][BEWindowTest]::SetThreadDpiAwarenessContext($previous)
    if ($app) {
        if (!$app.HasExited) {
            if (Test-Owner $hwnd) { [void][BEWindowTest]::PostMessageW($hwnd,16,0,0) }
            if (!$app.WaitForExit(5000)) { $app.Kill(); $app.WaitForExit() }
        }
        $report.exitCode=$app.ExitCode
        $app.Dispose()
    }
    $report | ConvertTo-Json -Depth 5 | Tee-Object -FilePath "$out/window.json"
}
