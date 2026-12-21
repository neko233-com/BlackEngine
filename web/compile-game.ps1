#requires -Version 7.5
# The Wang C++ emitter backend was retired. Web and mini-game gameplay must
# move to the wang-embed/wanglib host before these exports can be restored.
param([Parameter(Mandatory)][string]$Wang,
      [Parameter(Mandatory)][string]$Entry,
      [Parameter(Mandatory)][string]$Stage,
      [switch]$Sprites,
      [switch]$MiniGame,
      [ValidatePattern('\A[0-9a-f]{64}\z')][string]$HotSchema)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
. "$root/tools/wang.ps1"
Assert-BeEmbedHostRequired ($MiniGame ? 'Mini-game' : 'Web')