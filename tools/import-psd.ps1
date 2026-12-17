#requires -Version 7.5
param(
    [Parameter(Mandatory)][string]$Psd,
    [Parameter(Mandatory)][string]$OutDir
)
$ErrorActionPreference = 'Stop'
$source = (Get-Item -LiteralPath $Psd).FullName
$dest = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutDir)
if (!(Test-Path -LiteralPath "$PSScriptRoot/psd/node_modules/ag-psd")) {
    throw 'Install the pinned PSD parser first: npm ci --prefix tools/psd --ignore-scripts'
}
& node "$PSScriptRoot/psd/cli.mjs" $source $dest
if ($LASTEXITCODE) { throw 'PSD import failed; previous descriptor retained.' }
