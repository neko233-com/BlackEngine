#requires -Version 7.7
param([Parameter(Mandatory)][string]$OutFile)
$ErrorActionPreference='Stop'
& "$PSScriptRoot/../build-presentation.ps1" -OutFile $OutFile -Target ios
