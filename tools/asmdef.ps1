#requires -Version 7.5
# Cached native AsmdefCli wrapper: `be asmdef validate <dir> [--platform P] [--define D,D]`
#                                  `be asmdef prune <dir> --entries a,b [--disabled x,y]`
# Builds src/tools/AsmdefCli.wang through the content-addressed build cache, then runs it.
# The CLI is read-only: it never writes, moves or deletes files under the scanned directory.
param(
    [Parameter(ValueFromRemainingArguments = $true)][string[]]$CliArgs
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"

$engine = Split-Path -Parent $PSScriptRoot
$binDir = [IO.Path]::Combine($engine, 'build', 'asmdef-cli')
$built = Invoke-BeBuildBin -Wang (Get-Wang) -Entry (Join-Path $engine 'src/tools/AsmdefCli.wang') -OutDir $binDir `
    -ExtraArgs @('--backend', 'native', '--no-plugins') -TimeoutSeconds 300 -Root $engine

$psi = [Diagnostics.ProcessStartInfo]::new($built.Exe.FullName)
$psi.UseShellExecute = $false
$psi.CreateNoWindow = $true
$psi.RedirectStandardOutput = $true
$psi.RedirectStandardError = $true
$psi.StandardOutputEncoding = [Text.Encoding]::UTF8
$psi.StandardErrorEncoding = [Text.Encoding]::UTF8
foreach ($arg in $CliArgs) { $psi.ArgumentList.Add($arg) }
$child = [Diagnostics.Process]::Start($psi)
$outTask = $child.StandardOutput.ReadToEndAsync()
$errTask = $child.StandardError.ReadToEndAsync()
if (!$child.WaitForExit(60000)) {
    try { $child.Kill($true) } catch {}
    throw 'asmdef timed out after 60s'
}
$code = $child.ExitCode
$child.Dispose()
$text = $outTask.GetAwaiter().GetResult()
$stderr = $errTask.GetAwaiter().GetResult()

$match = [regex]::Match($text, '(?m)^\{.*"format":"blackengine\.asmdef/1".*\}\s*$')
if (!$match.Success) { throw "Unexpected asmdef output: $text$stderr" }
$summary = $match.Value.Trim() | ConvertFrom-Json -DateKind String
$errProp = $summary.PSObject.Properties['errors']
$reason = if ($summary.PSObject.Properties['error']) { [string]$summary.error } elseif ($errProp) { [string]($errProp.Value -join '; ') } else { '' }
if ($code -ne 0) { throw "asmdef rejected: $reason" }
if (!$summary.ok) { throw "asmdef rejected: $reason" }
$summary | ConvertTo-Json -Compress
