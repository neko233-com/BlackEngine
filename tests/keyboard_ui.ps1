#requires -Version 7.5
# Share the disposable project, isolated local profile and native event harness.
param([string]$Wang=$env:WANG_EXE,[string]$Engine="$PSScriptRoot/../../BlackEngine",[switch]$Sprites)
$ErrorActionPreference='Stop'
& "$PSScriptRoot/pad_ui.ps1" -Keyboard -Wang $Wang -Engine $Engine -Sprites:$Sprites
