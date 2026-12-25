#requires -Version 7.5
# Resolve official Wang libraries from the current compiler installation.
# Never assumes ../wang/libraries; WANG_LIBRARIES / WANG_HOME / WANG_EXE win.
param([string]$WangExe = '')
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
. "$root/scripts/guard.ps1"
$exe = if ($WangExe) { $WangExe } else { try { Get-Wang } catch { '' } }
$resolved = Get-BeWangLibraries $exe
$count = 0
if ($resolved.Ok) {
    $count = @(Get-ChildItem -LiteralPath $resolved.Path -Directory -Force -ErrorAction SilentlyContinue |
        Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'wang.toml') -PathType Leaf }).Count
}
[ordered]@{
    ok = [bool]$resolved.Ok
    format = 'be.wang-libraries/1'
    path = $resolved.Path
    source = $resolved.Source
    wangExe = $exe
    packages = $count
    hint = if ($resolved.Ok) { '' } else { 'Set WANG_HOME, WANG_LIBRARIES or a valid WANG_EXE to locate official libraries' }
} | ConvertTo-Json -Compress
