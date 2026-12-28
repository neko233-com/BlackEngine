#requires -Version 7.7
# Check a staged Full install without downloading vendor SDKs, opening installers
# or reading the user's Android cache. Pass -Modules for local ZIP verification.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Engine,[string]$Modules)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
$Engine=(Get-Item -LiteralPath $Engine).FullName
$be="$Engine/tools/be.ps1"
$runtime="$Engine/tools/platform-runtime.ps1"
if (!(Test-Path "$Engine/distribution.json")) {throw 'Supply a staged Full installation'}
if ($Modules) {$Modules=(Get-Item -LiteralPath $Modules).FullName}
$lease=New-BeRunCache
$previous=@{}
foreach ($key in 'BLACKENGINE_OFFLINE','BLACKENGINE_RUNTIME_ROOT','BLACKENGINE_ANDROID_ROOT','BLACKENGINE_BUNDLE') {
    $previous[$key]=[Environment]::GetEnvironmentVariable($key)
}
function Expect-Refusal([scriptblock]$Run,[string]$Pattern) {
    try {$null=& $Run} catch {if ($_.Exception.Message -notmatch $Pattern) {throw};return}
    throw "Expected refusal matching $Pattern"
}
try {
    $env:BLACKENGINE_OFFLINE='1'
    $env:BLACKENGINE_BUNDLE=$null
    $env:BLACKENGINE_ANDROID_ROOT=$null
    $env:BLACKENGINE_RUNTIME_ROOT="$($lease.FullName)/private"
    $initial=& $be platform list | ConvertFrom-Json
    $android=$initial.platforms[1]
    if ($initial.format -cne 'be.platform-setup/1' -or ($initial.platforms.id -join ',') -cne 'desktop,android,ios' -or
        $android.ready -or $android.missing -cnotcontains 'Wang Embed' -or
        $android.next -notmatch 'accept-licenses') {throw 'Wrong cold platform status'}
    Expect-Refusal {& $be platform install android} 'Android SDK terms'
    Expect-Refusal {& $be platform install desktop --simulator} 'Simulator is an iOS option'
    Expect-Refusal {& $runtime -Target android -Action Require} 'be platform install android'
    if ([IO.Path]::Exists($env:BLACKENGINE_RUNTIME_ROOT)) {throw 'Inspection or refused install changed private storage'}
    $bad=[IO.Directory]::CreateDirectory("$($lease.FullName)/bad").FullName
    $file=Join-Path $bad $android.details.runtime
    [IO.File]::WriteAllText($file,'invalid')
    Expect-Refusal {& $runtime -Target android -Action Install -Mirror $bad} 'mismatch|size|length'
    if ($Modules) {
        foreach ($id in 'android','ios') {
            $first=& $runtime -Target $id -Action Install -Mirror $Modules
            $reuse=& $runtime -Target $id -Action Install -Mirror $bad
            if (!$first.installed -or $first.source -cne 'local' -or $reuse.source -cne 'cache') {throw "Failed to reuse $id module"}
            $entry=@($first.entries.Keys)[0]
            [IO.File]::WriteAllText((Join-Path $first.root $entry),'damaged')
            Expect-Refusal {& $runtime -Target $id -Action Require} "be platform install $id"
        }
    }
    [ordered]@{ok=$true;offline=$true;modules=[bool]$Modules;host=$initial.host}|ConvertTo-Json -Compress
} finally {
    foreach ($key in $previous.Keys) {[Environment]::SetEnvironmentVariable($key,$previous[$key])}
    Close-BeRunCache $lease
}
