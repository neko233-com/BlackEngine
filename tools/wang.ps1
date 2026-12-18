#requires -Version 7.5
if (![IO.File]::Exists("$PSScriptRoot/../scripts/guard.ps1")) {
    throw 'BlackEngine process guard missing. Restore scripts/guard.ps1 from this engine version.'
}
. "$PSScriptRoot/../scripts/guard.ps1"
