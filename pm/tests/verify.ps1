#requires -Version 7.7
# Run on an idle workspace. The simultaneous writer probe uses both guard slots.
param([switch]$OfflineUI)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/../../scripts/guard.ps1"
$wang=Get-Wang
$pm=(Get-Item "$PSScriptRoot/..").FullName
$lease=New-BeRunCache
try{
    & "$pm/build.ps1"
    Push-Location $pm
    try{
        foreach($mode in 'vm','native'){
            $params=@('test','tests','-j','2')
            if($mode -eq 'native'){$params+='--native'}
            Invoke-BeProcess $wang $params 160
        }
    }finally{Pop-Location}
    $reports="$($lease.FullName)/reports"
    Invoke-BeProcess (Get-Command node.exe).Source @('--test',"$PSScriptRoot/web.test.mjs","$PSScriptRoot/patch.test.mjs") 45
    & "$PSScriptRoot/cli.ps1" -ExportDir $reports -OfflineUI:$OfflineUI
    & "$PSScriptRoot/acceptance.ps1"
    & "$PSScriptRoot/pivots.ps1"
    & "$PSScriptRoot/concurrent.ps1"
}finally{Close-BeRunCache $lease}
