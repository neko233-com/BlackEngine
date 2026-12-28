#requires -Version 7.7
[CmdletBinding()]
param([Parameter(Mandatory)][ValidateSet('macos','windows','linux','web','android','apk','aab','ios')][string]$Target,
      [Parameter(Mandatory)][string]$Project,[string]$OutDir,[ValidateSet('default','disabled','low','medium','high')][string]$StripLevel='default')
$ErrorActionPreference='Stop'
$Project=(Get-Item -LiteralPath $Project).FullName
if (!$OutDir) { $OutDir=Join-Path $Project ("build/"+$Target+'-'+[guid]::NewGuid().ToString('N')) }
$OutDir=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutDir)
if ([IO.Path]::Exists($OutDir)) {throw 'Select a new build directory'}
$options=@{Project=$Project;OutDir=$OutDir;StripLevel=$StripLevel}
if ($Target -eq 'aab') { $options.AppBundle=$true }
$platform=if ($Target -in 'aab','apk') {'android'} else {$Target}
$before=$env:PATH
try {
    $log=@(& "$PSScriptRoot/player.ps1" $platform @options)
    if (!$? -or ![IO.Directory]::Exists($OutDir)) {throw "Player build failed: $($log -join ' ')"}
    [ordered]@{ok=$true;target=$Target;output=$OutDir}|ConvertTo-Json -Compress
} finally { $env:PATH=$before }
