#requires -Version 7.7
# POSIX Editor supervisor. Only the process created here can be stopped.
param([Parameter(Mandatory)][string]$Project,
      [ValidateRange(1024,65535)][int]$Port,
      [ValidateSet('auto','cdn','feed','static')][string]$Mode,
      [ValidatePattern('^[a-f0-9]{32}$')][string]$Ticket,
      [int]$Owner)
$ErrorActionPreference='Stop'
$handle="/tmp/be-cdn-$Ticket"
if (![IO.File]::Exists($handle)) {return}
$editor=Get-Process -Id $Owner
$engine=[IO.Path]::GetFullPath("$PSScriptRoot/../..")
$node=(Get-Command node -CommandType Application | Select-Object -First 1).Source
$info=[Diagnostics.ProcessStartInfo]::new($node)
$info.WorkingDirectory=$engine
$info.UseShellExecute=$false
$info.RedirectStandardOutput=$true
$info.RedirectStandardError=$true
foreach ($arg in "$engine/tools/hot-server.mjs",'--project',$Project,'--mode',$Mode,'--port',"$Port",'--owner',"$PID") {
    $info.ArgumentList.Add($arg)
}
$log=[IO.File]::Open("$handle.log",'CreateNew','Write','ReadWrite')
try {
    $child=[Diagnostics.Process]::Start($info)
    try {
        $errorText=$child.StandardError.ReadToEndAsync()
        $line=$child.StandardOutput.ReadLineAsync()
        while (!$editor.HasExited -and [IO.File]::Exists($handle)) {
            if ($line.Wait(100)) {
                if ($null -eq $line.Result) {break}
                if ($log.Length -lt 60000) {
                    $log.Write([Text.Encoding]::UTF8.GetBytes($line.Result+"`n"))
                    $log.Flush()
                }
                $line=$child.StandardOutput.ReadLineAsync()
            }
        }
        if (!$child.HasExited) {$child.Kill($true)}
        $child.WaitForExit()
        if ($errorText.Result) {throw $errorText.Result.Trim()}
    } finally {
        if (!$child.HasExited) {$child.Kill($true)}
        $child.Dispose()
    }
} finally {$log.Dispose()}
