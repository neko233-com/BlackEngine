#requires -Version 7.7
# Compare simultaneous content, excluding the HUD. Positive-height BGRA8
# is the wang-gui capture format on all three desktop hosts.
[CmdletBinding()]
param([string]$Shots=(Join-Path $PSScriptRoot '../build/shots'))
$ErrorActionPreference='Stop'

function Get-GiFrame([string]$Name) {
    $data=[IO.File]::ReadAllBytes((Join-Path $Shots "$Name.bmp"))
    if ($data.Length -ne 8294454 -or [BitConverter]::ToUInt16($data,0) -ne 19778 -or
        [BitConverter]::ToInt32($data,10) -ne 54 -or [BitConverter]::ToInt32($data,18) -ne 1920 -or
        [BitConverter]::ToInt32($data,22) -ne 1080 -or [BitConverter]::ToUInt16($data,28) -ne 32) {
        throw "Expected a 1920x1080 BGRA8 capture for $Name"
    }
    return ,$data
}

function Measure-GiDelta([string]$A,[string]$B,[int]$Left,[int]$Top,[int]$Width,[int]$Height) {
    $aPixels=Get-GiFrame $A
    $bPixels=Get-GiFrame $B
    $changed=0
    $samples=0
    for ($y=$Top; $y -lt $Top+$Height; $y+=4) {
        $offset=54+4*(1920*(1079-$y)+$Left)
        for ($x=0; $x -lt $Width; $x+=4) {
            $p=$offset+4*$x
            $diff=[Math]::Abs([int]$aPixels[$p]-$bPixels[$p])+
                  [Math]::Abs([int]$aPixels[$p+1]-$bPixels[$p+1])+
                  [Math]::Abs([int]$aPixels[$p+2]-$bPixels[$p+2])
            if ($diff -gt 12) { $changed++ }
            $samples++
        }
    }
    return [Math]::Round($changed/$samples,5)
}
# Regions capture the left wall and cargo, the guard's floor reflection and
# the full central frame. Thresholds tolerate small driver rounding changes.
$bounce=Measure-GiDelta fps-indirect fps-indirect-off 90 320 560 520
$mirror=Measure-GiDelta fps-reflections fps-reflections-clear 860 690 150 114
$combined=Measure-GiDelta fps-gi fps-direct 100 200 1616 650
$restored=Measure-GiDelta fps-gi fps-lamp-restored 100 200 1616 650
[ordered]@{indirectChanged=$bounce;floorChanged=$mirror;lightingChanged=$combined;restoredChanged=$restored} | ConvertTo-Json -Compress
if ($bounce -lt 0.05 -or $mirror -lt 0.05 -or $combined -lt 0.1 -or $restored -gt 0.001) {
    throw 'GI lighting, reflection or light restoration comparison failed'
}
