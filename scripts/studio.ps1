#requires -Version 7.5
# Extracted distribution entry. Project paths always open the native editor.
param([Parameter(Position=0)][string]$Mode=$env:BLACKENGINE_PROJECT)

$ErrorActionPreference = 'Stop'
if ($Mode -notin 'admin','shots','smoke','sandbox') {
    & "$PSScriptRoot/scripts/editor.ps1" $Mode
    return
}
if ($Mode -eq 'sandbox') { $Mode='editor' }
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
