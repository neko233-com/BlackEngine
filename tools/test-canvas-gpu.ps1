#requires -Version 7.5
# End-to-end hardware gate. The command under test guards its native build
# and renderer. Keep all fixtures and generated PNGs inside an outer lease.
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=Split-Path $PSScriptRoot
. "$root/scripts/guard.ps1"
function Read-CanvasGpuResult([string[]]$Options,[int]$ExpectedExit){
    $lines=@(& "$PSScriptRoot/be.ps1" cui canvas-gpu @Options)
    if($LASTEXITCODE -ne $ExpectedExit -or $lines.Count -ne 1){
        throw "Expected one record and exit $ExpectedExit. Received $LASTEXITCODE and $lines"
    }
    $report=$lines[0] | ConvertFrom-Json -AsHashtable -DateKind String
    if($report.schema -cne 'blackengine.canvas-gl-check/1' -or $report.ok -ne ($ExpectedExit -eq 0)){
        throw "Invalid hardware result $lines"
    }
    return $report
}
$lease=New-BeRunCache
try{
    $fixture=Join-Path $root 'examples/preview/Station.canvas'
    $png=Join-Path $lease.FullName 'GPU 屏幕 01.png'
    $full=Read-CanvasGpuResult @($fixture,$png,'verify') 0
    if($full.png -cne $png -or $full.asset.frame_hash -ne 6940184152721403 -or $full.asset.draw_calls -ne 1 -or
        $full.asset.quads -ne 98 -or !$full.asset.closed -or $full.synthetic.at_capacity.quads -ne 640 -or
        ($full.synthetic.layers.draw_calls -join ',') -cne '3,3,1'){throw 'Unexpected reference frame or hardware batching'}
    $hash=(Get-FileHash -LiteralPath $png).Hash
    $single=Join-Path $lease.FullName '空画布 & [01].canvas'
    $fresh=Join-Path $lease.FullName 'Empty.png'
    [IO.File]::WriteAllText($single,"BECANVAS1`t33`t17`t4`t123456")
    $empty=Read-CanvasGpuResult @($single,$fresh) 0
    if($empty.Contains('synthetic') -or $empty.asset.source -cne $single -or $empty.asset.pixels -ne 561 -or
        $empty.asset.uploads -ne 0 -or $empty.asset.draw_calls -ne 0 -or $empty.asset.mismatch_pixels -ne 0){
        throw 'Unexpected empty frame or unsolicited synthetic checks'
    }
    $bad=Join-Path $lease.FullName 'rejected.png'
    foreach($target in $png,"$($png):other.png"){
        $denied=Read-CanvasGpuResult @($fixture,$target) 1
        if($denied.stage -cne 'paths'){throw 'Existing output or alternate stream reached the build'}
    }
    [IO.File]::WriteAllText($single,'x'*32769)
    if((Read-CanvasGpuResult @($single,$bad) 1).stage -cne 'paths'){throw 'Oversize file reached the build'}
    [IO.File]::WriteAllText($single,'bad header')
    $broken=Read-CanvasGpuResult @($single,$bad) 1
    if($broken.error -notlike '*invalid BECANVAS1 header*' -or (Test-Path -LiteralPath $bad) -or
       (Get-FileHash -LiteralPath $png).Hash -cne $hash){throw 'Unexpected error, damaged PNG or partial output'}
    "PASS canvas GPU CLI $($full.asset.renderer) RGB $($full.asset.frame_hash) draws 1 / 3,3,1 / 0"
}finally{Close-BeRunCache $lease}
