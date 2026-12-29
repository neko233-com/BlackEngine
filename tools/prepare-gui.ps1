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
if($PSBoundParameters.ContainsKey('Wang') -and !(Test-Path -LiteralPath $Wang -PathType Leaf)){throw "Invalid Wang path: $Wang"}
if(Get-BeInstalledBundle){
    $null=Initialize-BeToolchain -Offline:$Offline
}else{
    if($env:WANG_HOME -and ![IO.Path]::IsPathFullyQualified($env:WANG_HOME)){throw 'WANG_HOME must be an absolute directory'}
    # Only be prepares the engine's cache. Never resolve a project's dependencies.
    $editor=Join-Path $PSScriptRoot '../editor'
    $enginePin=Read-BeGuiPin ([IO.File]::ReadAllText("$editor/wang.toml")) ([IO.File]::ReadAllText("$editor/wang.lock"))
    if($pin.Tag -cne $enginePin.Tag -or $pin.Commit -cne $enginePin.Commit){throw 'Project wang-gui release differs from editor/wang.lock'}
    $compiler=Get-Wang -WangExe $Wang
    $flags=@('run','tools/be.wang','--','prepare-gui')
    if($Offline -or $env:BLACKENGINE_OFFLINE -ceq '1'){$flags+='--offline'}
    $before=$env:WANG_EXE
    Push-Location -LiteralPath "$PSScriptRoot/.."
    try {
        $env:WANG_EXE=$compiler
        Invoke-BeProcess $compiler $flags 180 | Out-Null
    } finally {
        Pop-Location
        $env:WANG_EXE=$before
    }
}
$root=Get-BeGuiRoot -Editor $projectRoot
[ordered]@{package='wang-gui';tag=$pin.Tag;commit=$pin.Commit;root=$root}|ConvertTo-Json -Compress
