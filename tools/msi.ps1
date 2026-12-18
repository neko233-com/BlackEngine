#requires -Version 7.5
# Compatibility entry for desktop tools. The separate game Player retains
# its own installer, application identity and explicit installation tests.
[CmdletBinding()]
param(
    [string]$Version = "",
    [string]$OutDir = "",
    [switch]$Player,
    [switch]$VerifyInstall,
    [switch]$Msi,
    [switch]$Plan,
    [ValidateSet('zip','exe,zip')][string]$Formats
)

$ErrorActionPreference = "Stop"
if ($Player) {
    foreach ($key in $PSBoundParameters.Keys) {
        if ($key -notin 'Player','Version','OutDir','VerifyInstall') { throw "Unsupported player option: $key" }
    }
    & "$PSScriptRoot/windows/build.ps1" -Version $Version -OutDir $OutDir -VerifyInstall:$VerifyInstall
    return
}
if ($VerifyInstall -or $OutDir) { throw 'VerifyInstall and OutDir require -Player' }
if ($Msi -and $Formats) { throw 'Specify only one desktop output. Use -Msi or -Formats zip.' }
& "$PSScriptRoot/../scripts/pack.ps1" -Version $Version -Plan:$Plan -Msi:$Msi
