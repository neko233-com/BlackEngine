#requires -Version 7.5
# Explicit local maintenance only; never invoked from build, packaging or tests.
# Pass -Proof the proof directory printed by this checkout's pack-editor.ps1.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Proof,
    [switch]$Authorized,
    [switch]$AllowStopPlay
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
if (!$Authorized -or !$IsWindows -or ![Environment]::Is64BitProcess) {
    throw 'Requires explicit local update authorization (-Authorized) on Windows x64.'
}
$root=Split-Path $PSScriptRoot
$installer=Join-Path $PSScriptRoot 'install-editor.ps1'
$base='BlackEngine-Editor-0.1.0-windows-x64.msi'
$package=Join-Path $root "dist/$base"
$distExe=Join-Path $root 'dist/BlackEngine-Editor.exe'
$local=[Environment]::GetFolderPath('LocalApplicationData')
$dest=Join-Path $local 'BlackEngine-Editor'
$exe=Join-Path $dest 'BlackEngine-Editor.exe'
$link=Join-Path ([Environment]::GetFolderPath('Programs')) 'BlackEngine-Editor.lnk'
$config='HKCU:\Software\neko233\BlackEngine-Editor'

function Digest([string]$File) {
    (Get-FileHash -LiteralPath $File -Algorithm SHA256).Hash.ToLowerInvariant()
}
function PlainPath([string]$Path) {
    $entry=Get-Item -LiteralPath $Path -Force
    $current=$entry.FullName
    while ($current) {
        if ([IO.File]::GetAttributes($current) -band [IO.FileAttributes]::ReparsePoint) {
            throw "Unexpected link: $current"
        }
        $current=[IO.Path]::GetDirectoryName($current)
    }
    $entry.FullName
}
function CheckShortcut {
    $registration=Get-ItemProperty -LiteralPath $config
    $shortcut=(New-Object -ComObject WScript.Shell).CreateShortcut((PlainPath $link))
    if ($registration.Project -cne $project -or $registration.Engine -cne $engine -or
        [IO.Path]::TrimEndingDirectorySeparator($registration.Path) -ine $dest -or
        $shortcut.TargetPath -ine $exe -or $shortcut.Arguments -cne $expected -or
        [IO.Path]::TrimEndingDirectorySeparator($shortcut.WorkingDirectory) -ine $dest) {
        throw 'Editor registration or Start menu target changed. Resolve manually.'
    }
}
function CurrentEditor {
    $found=@(Get-Process -Name 'BlackEngine-Editor*' -ErrorAction Stop |
        Where-Object ProcessName -IEQ 'BlackEngine-Editor')
    if ($found.Count -gt 1) {throw 'Multiple Editor instances; close manually.'}
    if ($found.Count) {
        if ($found[0].Path -ine $exe) {throw 'Cannot establish installed Editor identity; close other copies manually.'}
        return $found[0]
    }
}
function Assert-SoleEditor($Process) {
    $current=CurrentEditor
    if (!$current -or $current.Id -ne $Process.Id -or $Process.HasExited) {
        throw 'Editor instance changed during update.'
    }
}
function CheckWindow([Diagnostics.Process]$Process) {
    $Process.Refresh()
    $hwnd=$Process.MainWindowHandle
    $info=Get-CimInstance Win32_Process -Filter "ProcessId=$($Process.Id)"
    $class=[Text.StringBuilder]::new(128)
    [uint32]$owner=0
    if ($Process.SessionId -ne [Diagnostics.Process]::GetCurrentProcess().SessionId -or
        $Process.Path -ine $exe -or !$info -or $info.ExecutablePath -ine $exe -or
        $info.CommandLine -ine ('"'+$exe+'" '+$expected) -or !$hwnd -or
        ![EditorUpdateWindow]::GetWindowThreadProcessId($hwnd,[ref]$owner) -or $owner -ne $Process.Id -or
        ![EditorUpdateWindow]::GetClassNameW($hwnd,$class,$class.Capacity) -or $class.ToString() -cne 'WangGpuDesktop' -or
        $Process.MainWindowTitle -cne $title -or !$Process.Responding -or ![EditorUpdateWindow]::IsWindowEnabled($hwnd)) {
        throw 'Editor process, window or project mismatch; refusing to control this instance.'
    }
    return $hwnd
}
function CloseForUpdate([Diagnostics.Process]$Process) {
    # Hold the original process object across exit so PID reuse cannot
    # turn the wait or exit-code check into a lookup of a later process.
    $null=$Process.Handle
    $children=@(Get-CimInstance Win32_Process -Filter "ParentProcessId=$($Process.Id)")
    $game=Join-Path $project 'build\player\Game.exe'
    $profiles=Join-Path $local 'BlackEngine\EditorPlayers'
    $allowed=@('p1','p2' | ForEach-Object {'"'+$game+'" --player-id '+$_+' --profile-root "'+$profiles+'"'})
    foreach ($child in $children) {
        if ($child.Name -ieq 'conhost.exe') {continue}
        if (!$AllowStopPlay -or $child.ExecutablePath -ine $game -or $child.CommandLine -notin $allowed) {
            throw 'Editor has active tasks. Stop them first; -AllowStopPlay permits ordinary local Play only.'
        }
    }
    Assert-SoleEditor $Process
    $hwnd=CheckWindow $Process
    # gui.guard disables SC_CLOSE while the document or a field is dirty.
    # Never bypass this with WM_CLOSE, CloseMainWindow, auto-save or a kill.
    $menu=[EditorUpdateWindow]::GetSystemMenu($hwnd,$false)
    if (!$menu -or ([EditorUpdateWindow]::GetMenuState($menu,0xF060,0) -band 3) -or
        [EditorUpdateWindow]::IsIconic($hwnd)) {
        throw 'Editor minimized, close unavailable or changes pending. Restore, review and save manually.'
    }
    if (![EditorUpdateWindow]::PostMessageW($hwnd,0x0112,0xF060,0)) {throw 'System Close request failed'}
    if (!$Process.WaitForExit(20000) -or $Process.ExitCode -ne 0 -or (CurrentEditor)) {
        throw 'Editor did not exit cleanly. Installation aborted; no further close requests.'
    }
}

$gate=[Threading.Mutex]::new($false,'Local\BlackEngineEditorLocalUpdate')
if (!$gate.WaitOne(0)) {$gate.Dispose();throw 'Another local Editor update is active'}
try {
    $proofDir=PlainPath $Proof
    if ((Split-Path $proofDir) -ine (Join-Path $root 'build') -or
        (Split-Path $proofDir -Leaf) -cnotmatch '^msi-[a-f0-9]{32}$') {throw 'Use a local pack-editor proof directory'}
    $msiHash=Digest (PlainPath $package)
    $native=Digest (PlainPath $distExe)
    & "$PSScriptRoot/native-editor.ps1" -Verify $distExe
    $release=PlainPath "$proofDir/unpacked/File/ReleaseInfo"
    $manifest=Get-Content -LiteralPath $release -Raw | ConvertFrom-Json
    $binary=@($manifest.files | Where-Object path -CEQ 'BlackEngine-Editor.exe')
    if ((Digest (PlainPath "$proofDir/$base")) -cne $msiHash -or
        (Digest (PlainPath "$proofDir/unpacked/File/EditorExe")) -cne $native -or
        $binary.Count -ne 1 -or $binary[0].sha256 -cne $native) {throw 'MSI proof and dist binary differ'}

    $registered=Get-ItemProperty -LiteralPath $config
    $engine=PlainPath $registered.Engine
    $project=PlainPath $registered.Project
    if ($engine -ine (PlainPath "$root/../BlackEngine") -or (Test-Path -LiteralPath "$project/.editor-disposable")) {
        throw 'Expected the sibling engine and a registered non-QA project'
    }
    $expected='--project "'+$project+'" --engine "'+$engine+'"'
    $options=@{Engine=$engine;Project=$project;Package=$package}
    $plan=& $installer @options -DryRun | ConvertFrom-Json
    if ($plan.exe -ine $exe -or $plan.shortcut -ine $link -or $plan.arguments -cne $expected) {
        throw 'Unexpected deployment path or arguments'
    }
    CheckShortcut
    $meta=Get-Content -LiteralPath "$project/blackengine.project.json" -Raw | ConvertFrom-Json
    if ($meta.format -cne 'blackengine.project/1' -or !$meta.name) {throw 'Unexpected project'}
    $title=$meta.name+' — BlackEngine Editor'
    $msi=New-Object -ComObject WindowsInstaller.Installer
    $db=$msi.OpenDatabase($package,0)
    $view=$db.OpenView("SELECT Value FROM Property WHERE Property = 'EditorReleaseSHA256'")
    try {
        [void]$view.Execute()
        if ($view.Fetch().StringData(1) -cne (Digest $release)) {throw 'Proof does not match MSI release manifest'}
    } finally {
        [void]$view.Close()
        [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($view)
        [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($db)
    }
    if (!('EditorUpdateWindow' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Runtime.InteropServices;
public static class EditorUpdateWindow {
    [DllImport("user32.dll")] public static extern IntPtr GetSystemMenu(IntPtr hwnd, bool reset);
    [DllImport("user32.dll")] public static extern uint GetMenuState(IntPtr menu,uint item,uint flags);
    [DllImport("user32.dll")] public static extern bool IsZoomed(IntPtr hwnd);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr hwnd);
    [DllImport("user32.dll")] public static extern bool IsWindowEnabled(IntPtr hwnd);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hwnd,out uint pid);
    [DllImport("user32.dll",CharSet=CharSet.Unicode,ExactSpelling=true)] public static extern int GetClassNameW(IntPtr hwnd,StringBuilder name,int max);
    [DllImport("user32.dll",ExactSpelling=true)] public static extern bool PostMessageW(IntPtr hwnd,uint msg,IntPtr wp,IntPtr lp);
}
'@
    }
    $old=CurrentEditor
    $previous=if ($old) {$old.Id} else {0}
    $alreadyInstalled=$msi.ProductState($plan.product) -eq 5
    if (!$alreadyInstalled) {
        if ($old) {CloseForUpdate $old}
        if ((CurrentEditor) -or (Digest $package) -cne $msiHash -or (Digest $distExe) -cne $native) {
            throw 'Editor or package changed during preflight; installation aborted'
        }
        $result=& $installer @options | ConvertFrom-Json
    } else {
        $result=& $installer @options -VerifyOnly | ConvertFrom-Json
    }
    if (!$result.verified -or $result.native -cne $native -or $result.product -cne $plan.product -or
        (Digest $exe) -cne $native -or (Digest $package) -cne $msiHash) {throw 'Installed release mismatch'}
    CheckShortcut
    $running=CurrentEditor
    if (!$alreadyInstalled -and $running) {
        throw 'An Editor appeared during installation; refusing to launch or adopt another instance.'
    }
    if (!$running) {
        Start-Process -FilePath $link -WindowStyle Maximized
        $deadline=[datetime]::UtcNow.AddSeconds(25)
        do {
            Start-Sleep -Milliseconds 300
            $running=CurrentEditor
        } until (($running -and $running.MainWindowHandle -and $running.MainWindowTitle -ceq $title) -or [datetime]::UtcNow -ge $deadline)
        if (!$running) {throw 'No installed Editor after Start menu launch'}
    }
    Start-Sleep -Seconds 2
    $window=CheckWindow $running
    Assert-SoleEditor $running
    if (![EditorUpdateWindow]::IsZoomed($window) -or (Digest $running.Path) -cne $native) {
        throw 'Running Editor is not maximized or its binary does not match dist'
    }
    [ordered]@{
        product=$result.product;version=$result.version;verified=$true;alreadyInstalled=$alreadyInstalled
        native=$native;packageSHA256=$msiHash;files=$result.files;shortcut=$link;arguments=$expected
        previousPid=$previous;pid=$running.Id;hwnd=$window.ToInt64();title=$running.MainWindowTitle
        path=$running.Path;maximized=$true;responding=$true
    } | ConvertTo-Json
} finally {
    $gate.ReleaseMutex()
    $gate.Dispose()
}
