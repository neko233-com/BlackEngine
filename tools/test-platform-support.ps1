#requires -Version 7.7
# Check a staged Full install without downloading vendor SDKs, opening installers
# or reading the user's Android cache. Pass -Modules for local ZIP verification.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Engine,[string]$Modules)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
$Engine=(Get-Item -LiteralPath $Engine).FullName
$be=Join-Path $Engine (Get-BeExecutableName be)
$lock=Get-Content "$Engine/platforms/runtime.lock.json" -Raw | ConvertFrom-Json -AsHashtable
if (!(Test-Path "$Engine/distribution.json")) {throw 'Supply a staged Full installation'}
if ($Modules) {$Modules=(Get-Item -LiteralPath $Modules).FullName}
$lease=New-BeRunCache
$previous=@{}
foreach ($key in 'BLACKENGINE_OFFLINE','BLACKENGINE_RUNTIME_ROOT','BLACKENGINE_ANDROID_ROOT','BLACKENGINE_BUNDLE') {
    $previous[$key]=[Environment]::GetEnvironmentVariable($key)
}
function Invoke-Platform([string[]]$Tokens,[switch]$Refuse) {
    $raw=& $be @Tokens
    if((!$LASTEXITCODE) -eq [bool]$Refuse){throw "Unexpected result for $Tokens : $raw"}
    $raw | ConvertFrom-Json
}
try {
    $env:BLACKENGINE_OFFLINE='1'
    $env:BLACKENGINE_BUNDLE=$null
    $env:BLACKENGINE_ANDROID_ROOT=$null
    $env:BLACKENGINE_RUNTIME_ROOT="$($lease.FullName)/private"
    $initial=Invoke-Platform @('platform','list')
    if ($initial.format -cne 'be.downloads/1' -or $initial.components.id -notcontains 'android' -or
        $initial.components.id -contains 'pwsh' -or ($initial.components |Where-Object id -eq android).ready){throw 'Wrong cold platform status'}
    $null=Invoke-Platform @('platform','install','android') -Refuse
    $null=Invoke-Platform @('platform','install','desktop','--simulator') -Refuse
    if ([IO.Path]::Exists($env:BLACKENGINE_RUNTIME_ROOT)) {throw 'Inspection or refused install changed private storage'}
    $bad=[IO.Directory]::CreateDirectory("$($lease.FullName)/bad").FullName
    [IO.File]::WriteAllText("$bad/$($lock.modules.android.file)",'invalid')
    $invalid=Invoke-Platform @('download','install','android','--mirror',$bad) -Refuse
    if ($invalid.components[0].ready -or $invalid.components[0].error -notmatch 'mismatch|size|length'){throw 'Bad digest not rejected'}
    if ($Modules) {
        foreach ($id in 'web','android','ios') {
            $first=(Invoke-Platform @('download','install',$id,'--mirror',$Modules)).components[0]
            $reuse=(Invoke-Platform @('download','install',$id,'--mirror',$bad)).components[0]
            if (!$first.ready -or !$first.managed -or !$reuse.ready -or $reuse.path -cne $first.path) {throw "Failed to reuse $id module"}
            if(!$first.path.Replace('\','/').StartsWith($env:BLACKENGINE_RUNTIME_ROOT.Replace('\','/')+'/')){throw 'Expected private cache'}
            [IO.File]::WriteAllText($first.path,'damaged')
            if((Invoke-Platform @('download','status',$id)).components[0].ready){throw "Damaged $id module accepted"}
        }
    }
    [ordered]@{ok=$true;offline=$true;modules=[bool]$Modules;host=Get-BeHostTriple}|ConvertTo-Json -Compress
} finally {
    foreach ($key in $previous.Keys) {[Environment]::SetEnvironmentVariable($key,$previous[$key])}
    Close-BeRunCache $lease
}
