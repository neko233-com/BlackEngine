#requires -Version 7.5
# Stock project builds; observation is entirely outside the shipped player.
param([ValidateRange(1000,1000000)][int]$Frames=1800,
      [ValidateRange(1,100000)][int]$Warmup=120,
      [switch]$BuildOnly)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
. "$root/tools/wang.ps1"
$wang=Get-Wang
$proof=Join-Path $root ("build/web/frames-"+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path $proof
"Web frame evidence: $proof"
$record=[ordered]@{wangSha256=(Get-FileHash $wang).Hash.ToLowerInvariant();games=@{}}
foreach ($g in 'demo2d','demo3d') {
    $project=($g -eq 'demo2d') ? "$root/build/garden-v2" : "$root/build/islands"
    $id=& "$root/tools/player-identity.ps1" -Project $project -RequireGraph
    $meta=Get-Content "$project/blackengine.project.json" -Raw | ConvertFrom-Json
    if ($meta.template -cne $g) {throw "Expected $g project at $project"}
    $dir="$proof/players/$g"
    & "$root/tools/player.ps1" web -Project $project -OutDir $dir
    if (!(Test-Path -LiteralPath "$dir/index.html") -or (Test-Path -LiteralPath "$dir/game-host.mjs")) {
        throw "Expected a stock WebGPU project: $g"
    }
    $record.games[$g]=$id.applicationId
}
if ((Get-FileHash $wang).Hash.ToLowerInvariant() -cne $record.wangSha256) {throw 'Wang CLI changed during measurement build'}
$record|ConvertTo-Json|Set-Content -LiteralPath "$proof/players/build.json" -Encoding utf8NoBOM
if (!$BuildOnly) {
    & node "$PSScriptRoot/verify-frame-budget.mjs" $proof $Frames $Warmup
    if ($LASTEXITCODE) {throw "WebGPU measurement failed: $proof"}
} else {
    "Run: node web/verify-frame-budget.mjs $proof $Frames $Warmup"
}
