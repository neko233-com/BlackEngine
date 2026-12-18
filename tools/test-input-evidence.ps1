#requires -Version 7.5
param([Parameter(Mandatory)][string]$Report)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=Split-Path $PSScriptRoot
. "$root/scripts/input-plan.ps1"
$plan="$root/examples/input/search.steps.tsv"
$source=Get-Item -LiteralPath $Report
$valid=Test-BeInputEvidence $plan $source.FullName
if (!$valid.ok -or !$valid.verified -or $valid.frames -ne 6) {throw 'Baseline evidence unavailable'}
function Assert-ChangeDetected([string]$PlanFile,[string]$Expected) {
    try { $null=Test-BeInputEvidence $PlanFile "$path/report.json" }
    catch {
        if ($_.Exception.Message -notlike "$Expected*") {throw}
        return
    }
    throw "Accepted changed evidence, expected $Expected"
}
$lease=New-BeRunCache
try {
    $path=$lease.FullName
    $data=Get-Content $source.FullName -Raw|ConvertFrom-Json -AsHashtable -DateKind String
    Copy-Item -LiteralPath $source.FullName -Destination "$path/report.json"
    foreach ($file in $data.frames) { Copy-Item -LiteralPath (Join-Path $source.DirectoryName $file) -Destination "$path/$file" }
    $second=Test-BeInputEvidence $plan "$path/report.json"
    if ($second.framesSha256 -cne $valid.framesSha256) {throw 'Moving evidence changed the digest'}
    [IO.File]::WriteAllText("$path/other.tsv",[IO.File]::ReadAllText($plan).Replace("type`tCube","type`tCUBE"))
    Assert-ChangeDetected "$path/other.tsv" 'Report is incomplete'
    $data.trace[3].caret=3
    [IO.File]::WriteAllText("$path/report.json",($data|ConvertTo-Json -Depth 10 -Compress))
    Assert-ChangeDetected $plan 'Inconsistent assertion at step 4'
    $data.trace[3].caret=5
    $data.trace[10].image='../unrelated.png'
    [IO.File]::WriteAllText("$path/report.json",($data|ConvertTo-Json -Depth 10 -Compress))
    Assert-ChangeDetected $plan 'Missing frame at step 11'
    [IO.File]::WriteAllBytes("$path/report.json",[IO.File]::ReadAllBytes($source.FullName))
    $bytes=[IO.File]::ReadAllBytes("$path/step-20.png")
    $bytes[100]=$bytes[100] -bxor 1
    [IO.File]::WriteAllBytes("$path/step-20.png",$bytes)
    Assert-ChangeDetected $plan 'Changed PNG at step 20'
    "PASS archived evidence $($valid.frame_hash), rejected changed plan, assertion, image path and PNG"
} finally { Close-BeRunCache $lease }
