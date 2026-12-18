#requires -Version 7.5
# Project B contributes gameplay only. No assets, executable paths or build hooks.
param([Parameter(Mandatory)][string]$Project,[Parameter(Mandatory)][string]$CompareProject)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$tools="$PSScriptRoot/../.."
function Read-Source([string]$Path) {
    $identity=& "$tools/player-identity.ps1" -Project $Path -RequireGraph
    $meta=Get-Content -Raw -LiteralPath "$Path/blackengine.project.json" | ConvertFrom-Json -AsHashtable
    if ($meta['gameplay'] -cnotin @('src/gameplay.wang','src/GamePlay.wang') -or $meta['template'] -cnotin 'demo2d','demo3d') {
        throw 'Android comparison requires a 2D or 3D gameplay project'
    }
    $scan=& "$tools/reload-schema.ps1" -Source "$Path/src" -PackageRoot $Path
    [ordered]@{id=$identity.applicationId;template=$meta.template;schema=$scan.Schema;digest=$scan.Digest}
}
$a=Read-Source $Project
$b=Read-Source $CompareProject
if ($a.id -cne $b.id -or $a.template -cne $b.template) { throw 'Comparison requires the same applicationId and gameplay template' }
if ($a.schema -cne $b.schema) { throw 'Comparison state schema differs; keep files, imports and class layouts stable' }
if ($a.digest -ceq $b.digest) { throw 'No gameplay source changes to compare' }
[ordered]@{applicationId=$a.id;template=$a.template;schema=$a.schema;sourceA=$a.digest;sourceB=$b.digest}
