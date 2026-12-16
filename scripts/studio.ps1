#requires -Version 7.7
# Installed at the root of the extracted Windows package. Keep the layout
# (.be), screenshots (build/shots) and temporary files relative to that root
# even when the launcher is invoked from a different working directory.
param(
    [Parameter(Position = 0)]
    [ValidateSet('editor', 'admin', 'shots', 'smoke')]
    [string]$Mode = 'editor'
)

$ErrorActionPreference = 'Stop'
$exe = Join-Path $PSScriptRoot 'blackengine-studio.exe'
if (!(Test-Path -LiteralPath $exe -PathType Leaf)) {
    throw 'Run studio.ps1 from an extracted BlackEngine package containing blackengine-studio.exe.'
}
. "$PSScriptRoot/scripts/guard.ps1"
$timeout = if ($Mode -in 'shots', 'smoke') { 60 } else { 28800 }
Push-Location -LiteralPath $PSScriptRoot
try {
    Invoke-BeProcess -FilePath $exe -ArgumentList @('--mode', $Mode.ToLowerInvariant()) -TimeoutSeconds $timeout
} finally {
    Pop-Location
}
