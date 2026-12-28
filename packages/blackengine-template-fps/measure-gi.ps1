#requires -Version 7.7
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot '../../scripts/guard.ps1')
$wang=Get-Wang
Push-Location "$PSScriptRoot/window"
try {
    Invoke-BeProcess $wang @('build-bin','tests/GiTiming.wang','--backend','native','--no-plugins','-o','build/gi-timing') 180 -SlotWaitSeconds 30
    $ext=if ($IsWindows) {'.exe'} else {''}
    Invoke-BeProcess "$pwd/build/gi-timing/blackengine-template-fps-window$ext" @() 180 -SlotWaitSeconds 30
} finally { Pop-Location }
