#requires -Version 7.7
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot '../../scripts/guard.ps1')
$wang=Get-Wang
Push-Location $PSScriptRoot
try {
    Invoke-BeProcess $wang @('build-bin','tests/Transport.wang','--backend','native','--no-plugins','-o','build/test') 180 -SlotWaitSeconds 30
    $ext=if ($IsWindows) {'.exe'} else {''}
    Invoke-BeProcess "$PSScriptRoot/build/test/blackengine-realtime-gi$ext" @() 60 -SlotWaitSeconds 30
} finally { Pop-Location }
