#requires -Version 7.7
[CmdletBinding()]
param([Parameter(Mandatory)][string]$EngineRoot,[Parameter(Mandatory)][string]$Project)
$ErrorActionPreference='Stop'
$root=(Resolve-Path -LiteralPath $EngineRoot).Path
$projectRoot=(Resolve-Path -LiteralPath $Project).Path
if(!(Test-Path -LiteralPath "$root/tools/be.ps1" -PathType Leaf) -or
   !(Test-Path -LiteralPath "$projectRoot/blackengine.project.json" -PathType Leaf)){
    throw 'Expected the BlackEngine source workspace and a BlackEngine project'
}
. "$root/editor/tools/resolve-compiler.ps1"
$lock=Get-BeEditorRelease
$receipt=Get-Content -LiteralPath "$PSScriptRoot/editor-build.json" -Raw | ConvertFrom-Json -AsHashtable
$binary=Join-Path $PSScriptRoot 'bin/BlackEngine-Editor'
if((Get-BeInstalledBundle) -or $receipt.schema -cne 'be.editor-build/1' -or
    $receipt.target -cne (Get-BeHostTriple) -or $receipt.edition -cne 'source-workspace' -or
    $receipt.wangVersion -cne $lock.version -or $receipt.wangCommit -cne $lock.commit -or
    $receipt.compilerSha256 -cne $lock.assets[$receipt.target].compilerSha256 -or
    (Get-BeSha256File $binary) -cne $receipt.editorSha256){
    throw 'Editor binaries or the selected source workspace differ from the build receipt'
}
$prior=$env:WANG_EXE
# Opening the prebuilt Editor does not require the compiler. Use a separately
# provisioned compiler only after verifying the workspace's published pin.
$cli=& "$root/tools/wang-compiler.ps1" -Action Status | ConvertFrom-Json
if ($cli.installed -and !$prior) { $env:WANG_EXE=Resolve-PublishedEditorCompiler $cli.wangExe }
Push-Location -LiteralPath $projectRoot
try{
    Invoke-BeProcess $binary @('--engine',$root,'--project',$projectRoot) 28800 -SlotWaitSeconds 30 -EditorShell
}finally{Pop-Location;$env:WANG_EXE=$prior}
