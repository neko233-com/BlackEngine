#requires -Version 7.5
param(
    [Parameter(Mandatory)][string]$Directory,
    [ValidateRange(1024,65535)][int]$Port=17840,
    [string]$Certificate,[string]$PrivateKeyFile
)
$ErrorActionPreference='Stop'
$base=Get-Item -Force -LiteralPath $Directory
if (!$base.PSIsContainer -or $base.LinkType) {throw 'Expected a physical local feed directory'}
if ([bool]$Certificate -ne [bool]$PrivateKeyFile) {throw 'Specify both PEM files or neither'}
$cli=@("$PSScriptRoot/serve-feed.mjs",$base.FullName,$Port,$PID)
if ($Certificate) {
    $cli+=(Get-Item -LiteralPath $Certificate).FullName
    $cli+=(Get-Item -LiteralPath $PrivateKeyFile).FullName
}
& node @cli
if ($LASTEXITCODE) {throw 'Feed server failed'}
