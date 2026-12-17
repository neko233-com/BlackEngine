#requires -Version 7.5
# Serial local integration run, never a distribution build. MuMu uses temporary
# probe IDs. Windows, WebGPU and MuMu timings describe different clock intervals.
param(
    [switch]$MuMu,
    [ValidateRange(0,999)][int]$Instance=0,
    [ValidateRange(1800,120000)][int]$Frames=1800,
    [ValidateRange(0.001,60000)][double]$MaxP95Ms=20,
    [ValidateRange(0,32768)][double]$MaxGrowthMiB=32
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
if (!$MuMu -or !$IsWindows) {throw 'Use -MuMu on Windows to run isolated Android installations and local GPU tests'}
$root=Split-Path $PSScriptRoot
. "$PSScriptRoot/wang.ps1"
if (!$env:WANG_EXE) { $env:WANG_EXE=(Get-Item -LiteralPath "$root/../wang/target/release/wang.exe").FullName }
$env:WANG_EXE=Get-Wang
$compiler=(Get-FileHash -LiteralPath $env:WANG_EXE).Hash
$run=[IO.Directory]::CreateDirectory("$root/build/frame-runs/$([guid]::NewGuid().ToString('N'))").FullName
"Frame matrix: $run"

function Measure-Profile([string]$Name,[string]$Prefix,[string]$Parent,[string[]]$Command) {
    $log=Join-Path $run "$Name.log"
    Write-Host "Measuring $Name ($Frames frames per game)"
    & pwsh -NoProfile -NonInteractive -File @Command *> $log
    if ($LASTEXITCODE) {throw "Measurement failed: $log"}
    $dirs=@(Get-Content -LiteralPath $log -Encoding utf8 | Where-Object {$_.StartsWith($Prefix,[StringComparison]::Ordinal)})
    if ($dirs.Count -ne 1) {throw "Missing or ambiguous output path in $log"}
    $item=Get-Item -Force -LiteralPath $dirs[0].Substring($Prefix.Length)
    if (!$item.PSIsContainer -or $item.LinkType -or $item.Parent.FullName -ine (Get-Item -LiteralPath $Parent).FullName -or
        $item.Name -cnotmatch '\A(?:frames-)?[a-f0-9]{32}\z') {throw "Unexpected profile path in $log"}
    if ($compiler -cne (Get-FileHash -LiteralPath $env:WANG_EXE).Hash) {throw 'Wang compiler changed during run'}
    [IO.Path]::GetRelativePath($root,$item.FullName).Replace('\','/')
}
Push-Location $root
try {
    # Fail fast on missing optional browser tooling, before installing anything.
    & node --input-type=module -e "import {createRequire} from 'node:module';createRequire(new URL('./web/verify-frame-budget.mjs',import.meta.url))('playwright-core');"
    if ($LASTEXITCODE) {throw 'Expected Node 22.15+ with playwright-core available to web/ (see NODE_PATH)'}
    foreach ($game in 'build/garden-v2','build/islands') {
        $null=& "$PSScriptRoot/player-identity.ps1" -Project $game -RequireGraph
    }
    $paths=foreach ($p in 'garden-v2','islands') {
        $session=Measure-Profile $p 'Frame evidence=' 'build/preview' @('tools/windows/test-frame-budget.ps1','-Project',"build/$p",'-Frames',"$Frames")
        "$session/report.json"
    }
    $apk=Measure-Profile 'android' 'Output: ' 'build/android-frames' @('tools/android/measure-mumu.ps1','-Frames',"$Frames",'-Instance',"$Instance")
    $paths+="$apk/demo2d/report.json","$apk/demo3d/report.json"
    $web=Measure-Profile 'web' 'Web frame evidence: ' 'build/web' @('web/frame-budget.ps1','-Frames',"$Frames")
    $paths+="$web/demo2d.json","$web/demo3d.json"
    $paths|ConvertTo-Json|Set-Content -LiteralPath "$run/paths.json"
    $p95=$MaxP95Ms.ToString([cultureinfo]::InvariantCulture)
    $growth=$MaxGrowthMiB.ToString([cultureinfo]::InvariantCulture)
    & node tools/frame-budget.mjs --matrix --max-p95-ms $p95 --max-growth-mib $growth @paths > "$run/summary.json"
    if ($LASTEXITCODE) {throw "Invalid evidence or budget miss: $run"}
    $summary=Get-Content -LiteralPath "$run/summary.json" -Raw|ConvertFrom-Json
    foreach ($row in $summary.results) {
        if ($row.compilerSha256 -ine $compiler -or $row.frames -ne $Frames) {throw 'Unexpected compiler or workload'}
        "$($row.platform)/$($row.template) p95Ms=$($row.p95Ms) over16.67=$($row.overBudget) growthBytes=$($row.growthBytes)"
    }
    "PASS: $run/summary.json"
} finally { Pop-Location }
