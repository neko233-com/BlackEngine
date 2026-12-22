#requires -Version 7.7
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/../scripts/guard.ps1"
$root=Split-Path $PSScriptRoot
$lease=New-BeRunCache
try {
    $project="$($lease.FullName)/深层项目"
    $folder='assets/'+((1..6 | ForEach-Object {'town-square-'+$_+'-'+('artwork-'*5)}) -join '/')
    [void][IO.Directory]::CreateDirectory("$project/$folder")
    [IO.File]::WriteAllText("$project/blackengine.project.json",'{}')
    $rel="$folder/orbit.glb"
    [IO.File]::Copy("$root/assets/models/orbit.glb","$project/$rel")
    $cli="$root/tools/asset-guid.ps1"
    $first=& $cli ensure $project | ConvertFrom-Json
    $found=& $cli resolve $project $rel | ConvertFrom-Json
    if ($first.created -ne 1 -or $found.path -cne $rel -or $rel.Length -le 260) {throw 'Deep asset did not register'}
    $id=$found.guid
    $scene=[IO.File]::ReadAllText("$root/assets/models.scene.json").Replace('models/orbit.glb',"guid:$id")
    [IO.File]::WriteAllText("$project/assets/main.scene",$scene)
    $null=& $cli ensure $project
    $name='orbital.glb'
    $renamed=& $cli rename $project $rel $name | ConvertFrom-Json
    $target="$folder/$name"
    $current=& $cli resolve $project $id | ConvertFrom-Json
    if ($renamed.guid -cne $id -or $current.path -cne $target -or [IO.File]::Exists("$project/$rel") -or ![IO.File]::Exists("$project/$target.meta")) {throw 'GUID move was not stable'}
    $list=& "$root/tools/read-scene.ps1" "$project/assets/main.scene" -InspectModels
    if (($list -join '') -notmatch 'orbital.glb') {throw 'Scene lookup did not follow GUID'}
    $leaf=('p'*246)+'.glb'
    $near=& $cli rename $project $target $leaf | ConvertFrom-Json
    $nearFile="$folder/$leaf"
    if ($near.guid -cne $id -or ![IO.File]::Exists("$project/$nearFile.meta")) {throw 'A 255-unit sidecar must fit'}
    # A path reference forces a document edit. A blocked edit must roll
    # back the case-only move including a maximum-length metadata name.
    $scenePath="$project/assets/main.scene"
    $oldScene=$scene.Replace("guid:$id",$nearFile.Substring(7))
    [IO.File]::WriteAllText($scenePath,$oldScene)
    $capital=("P"*246)+".glb"
    $reader=[IO.File]::Open($scenePath,'Open','Read','Read')
    $blocked=$false
    try {
        try { $null=& $cli rename $project $nearFile $capital }
        catch { if ($_.Exception.GetBaseException() -isnot [IO.IOException]) {throw};$blocked=$true }
    } finally { $reader.Dispose() }
    $rolled=& $cli resolve $project $id | ConvertFrom-Json
    if (!$blocked -or $rolled.path -cne $nearFile -or [IO.File]::ReadAllText($scenePath) -cne $oldScene -or
        @(Get-ChildItem -LiteralPath "$project/$folder" -Force -File).Count -ne 2) { throw 'Rollback failed at maximum sidecar length' }
    $case=& $cli rename $project $nearFile $capital | ConvertFrom-Json
    $final=$case.to
    if ($case.guid -cne $id -or $final -cne "$folder/$capital") {throw 'Case-only rename failed'}
    $reject=0
    foreach ($bad in @(('x'+$leaf),'CON.glb','../else.glb','LPT0.glb','com¹.glb','CONIN$.glb','conout$.glb','nul .glb')) {
        try {$null=& $cli rename $project $final $bad}
        catch { $reject++; continue }
        throw 'Oversized sidecar, device name or traversal was accepted'
    }
    $after=& $cli resolve $project $id | ConvertFrom-Json
    if ($after.path -cne $final -or $reject -ne 8 -or ![IO.File]::Exists("$project/$final.meta")) {throw 'Rejected rename damaged the previous asset'}
    [ordered]@{ok=$true;host=[Runtime.InteropServices.RuntimeInformation]::OSDescription;relativeUnits=$final.Length;absoluteUnits="$project/$final.meta".Length;leafUnits=($leaf.Length+5);rejected=$reject;guidStable=$true;caseRollback=$blocked} | ConvertTo-Json -Compress
} finally { Close-BeRunCache $lease }
