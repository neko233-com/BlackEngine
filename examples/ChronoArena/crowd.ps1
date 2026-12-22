#requires -Version 7.7
param([ValidateSet('check','build','proof','play')][string]$Mode='check')
$ErrorActionPreference='Stop'
$engine=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
. (Join-Path $engine 'scripts/guard.ps1')
. (Join-Path $engine 'tools/resolve-gui.ps1')
$wang=Get-Wang
$previous=$env:WANG_HOME
Push-Location $PSScriptRoot
try {
    if(Test-Path -LiteralPath 'build/wang-home/.verified') {
        $env:WANG_HOME=(Resolve-Path 'build/wang-home').Path
    }
    [void](Get-BeGuiRoot -Editor $PSScriptRoot)
    $entry='src/CrowdPlayer.wang'
    if($Mode -eq 'check'){
        $test=@('test','tests/Crowd.test.wang','--strict')
        Invoke-BeProcess $wang $test 60 -SlotWaitSeconds 20
        Invoke-BeProcess $wang ($test+'--native') 60 -SlotWaitSeconds 20
        $entry='tests/CrowdPose.wang'
    }
    $name=[IO.Path]::GetFileNameWithoutExtension($entry)
    $options=@{
        Wang=$wang; Entry=$entry; Root=$engine
        OutDir="build/$name"; CacheRoot=(Join-Path $PSScriptRoot 'build/.be-build-cache')
        ExtraArgs=@('--backend','native','--no-plugins')
        LockedGui=$true;RequireOwnership=$true
        TimeoutSeconds=180;SlotWaitSeconds=20
    }
    $bin=Invoke-BeBuildBin @options
    "native=$entry cached=$($bin.Cached) build_ms=$($bin.ElapsedMs)"
    if($Mode -eq 'build'){return}
    if($Mode -eq 'check'){Invoke-BeProcess $bin.Exe.FullName @() 90 -SlotWaitSeconds 20}
    else{Invoke-BeProcess $bin.Exe.FullName @($Mode) 650 -SlotWaitSeconds 20}
} finally {
    Pop-Location
    $env:WANG_HOME=$previous
}
