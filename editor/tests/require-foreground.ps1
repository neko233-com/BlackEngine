#requires -Version 7.5
# Never call this from headless verification. This guard runs before any build,
# fixture setup, font load or HWND creation. Do not inherit persistent consent.
param([switch]$AllowForeground)
$ErrorActionPreference='Stop'
if (!$AllowForeground -or [Console]::IsInputRedirected -or ![Environment]::UserInteractive) {
    throw 'Foreground QA disabled. Use tools/verify-headless.ps1; for a manually authorized run use -AllowForeground in an interactive terminal.'
}
$answer=Read-Host 'This test opens native windows. Type FOREGROUND to allow this run only'
if ($answer -cne 'FOREGROUND') { throw 'Foreground QA not authorized.' }
