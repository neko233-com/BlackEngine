#requires -Version 7.7
param([switch]$WithWglStaging)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../scripts/guard.ps1"
$timer=[Diagnostics.Stopwatch]::StartNew()
$wang=Get-Wang
function Test-ViewSuite([string]$Directory,[string]$Target,[int]$Count) {
    Push-Location -LiteralPath $Directory
    try {
        foreach($mode in 'vm','native'){
            $arguments=@('test',$Target)
            $label='result'
            if($mode -eq 'native'){$arguments+='--native';$label='native'}
            $result=Invoke-BeProcess $wang $arguments 180 -SlotWaitSeconds 30
            $summary=$result -join ' '
            if($summary -match '\b[1-9]\d* (skipped|unsupported|failed)\b' -or
               $summary -notmatch ("\b"+$label+": "+$Count+" passed\b")){
                throw "Incomplete $mode test run. $summary"
            }
        }
    } finally {Pop-Location}
}
Test-ViewSuite $PSScriptRoot 'tests/View.test.wang' 4
$count=4
if($WithWglStaging){
    . "$PSScriptRoot/../../tools/resolve-gui.ps1"
    $null=Get-BeGuiRoot "$PSScriptRoot/gpu"
    Test-ViewSuite "$PSScriptRoot/gpu" 'tests/Texture.test.wang' 1
    $count++
}
$run=New-BeRunCache
$out=$run.FullName
try {
    Push-Location -LiteralPath $PSScriptRoot
    try {
        $null=Invoke-BeProcess $wang @('build-bin','examples/Island.wang','--backend','native','--no-plugins','-o',$out) 180 -SlotWaitSeconds 30
    } finally {Pop-Location}
    Push-Location -LiteralPath $out
    try {
        $hash=Invoke-BeProcess "$out/blackengine-image-view.exe" @() 90 -SlotWaitSeconds 30
        if(($hash -join '').Trim() -cne '-2773775950054263'){throw "Unexpected frame hash. $hash"}
        $shots=[IO.Directory]::CreateDirectory("$PSScriptRoot/../../build/shots").FullName
        Copy-Item -LiteralPath image-view.png -Destination $shots
    } finally {Pop-Location}
    [ordered]@{scope='image-view';interpreter=$count;native=$count;staging=$WithWglStaging.IsPresent;
        window=$false;frameHash=($hash -join '').Trim();png=(Join-Path $shots 'image-view.png');
        ms=$timer.ElapsedMilliseconds} | ConvertTo-Json -Compress
} finally {Close-BeRunCache $run}
