#requires -Version 7.5
# Run only in the disposable helper spawned by verify-maximized.ps1.
param([Parameter(Mandatory)][int]$Owner)
$ErrorActionPreference='Stop'
Add-Type -TypeDefinition @'
using System.Runtime.InteropServices;
public static class EditorConsoleProbe {
    [DllImport("kernel32.dll", SetLastError=true)] public static extern bool FreeConsole();
    [DllImport("kernel32.dll", SetLastError=true)] public static extern bool AttachConsole(uint processId);
    public static int Probe(uint owner) {
        if (!FreeConsole()) return -1;
        if (!AttachConsole(owner)) return Marshal.GetLastWin32Error();
        FreeConsole();
        return 0;
    }
}
'@
# Detach only this helper. An invalid PID or access denial is not proof.
$code=[EditorConsoleProbe]::Probe($Owner)
if (!$code) { throw 'Editor has a console' }
if ($code -ne 6) { throw "Inconclusive console probe: Win32 error $code" }
