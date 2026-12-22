#requires -Version 7.5
# Explicit setup, never called by the editor or offline recording.
[CmdletBinding()]
param([string]$Wang,[string]$Project=(Join-Path $PSScriptRoot '../editor'),[switch]$Offline)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../scripts/guard.ps1"
. "$PSScriptRoot/resolve-gui.ps1"
$projectRoot=(Resolve-Path -LiteralPath $Project -ErrorAction Stop).Path
$manifest=[IO.File]::ReadAllText((Join-Path $projectRoot 'wang.toml'))
$pin=Read-BeGuiPin $manifest ([IO.File]::ReadAllText((Join-Path $projectRoot 'wang.lock')))
$homeDir=if($env:WANG_HOME){$env:WANG_HOME}else{"$HOME/.wang"}
if(![IO.Path]::IsPathFullyQualified($homeDir)){throw 'WANG_HOME must be an absolute directory'}
$slot=Join-Path "$homeDir/pkg" (Get-BeGuiSlot $pin)
if(![IO.Directory]::Exists($slot)){
    if($Offline){throw "Missing cached wang-gui $($pin.Tag) for $projectRoot"}
    if(!$Wang){$Wang=Get-Wang}
    $git=Get-BeGuiGit
    $before=$env:PATH
    $run=New-BeRunCache
    try {
        $env:PATH="$(Split-Path $git)$([IO.Path]::PathSeparator)$before"
        # The probe has no build scripts, local dependencies or game sources.
        # Isolate --update so even a moved tag cannot rewrite the project lock.
        $app=$run.FullName
        $line=(Read-BeGuiBinding $manifest).Line
        $probe=@"
[package]
name = "be-gui-prepare"
version = "0.1.0"
entry = "main.wang"

[dependencies]
$line
"@
        [IO.File]::WriteAllText("$app/wang.toml",$probe)
        [IO.File]::WriteAllText("$app/main.wang",'fn main() {}')
        Invoke-BeProcess $Wang @('get','--update',$app) 180 | Out-Host
        $actual=Read-BeGuiPin $probe ([IO.File]::ReadAllText("$app/wang.lock"))
        if($actual.Commit -cne $pin.Commit){throw 'Published tag differs from the project wang.lock. No project files changed.'}
        if($actual.Typed -ne $pin.Typed){throw 'Incompatible Wang lock format. Use the project compiler or explicitly migrate the project lock.'}
    } finally {
        $env:PATH=$before
        Close-BeRunCache $run
    }
}
$root=Get-BeGuiRoot -Editor $projectRoot
[ordered]@{package='wang-gui';tag=$pin.Tag;commit=$pin.Commit;root=$root}|ConvertTo-Json -Compress
