#requires -Version 7.7
# One small native fixture, with an optional offscreen context. Do not
# create windows or touch a user's model directory to verify the failure path.
[CmdletBinding()]
param([switch]$Offscreen)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
. "$root/scripts/guard.ps1"
$wang=Get-Wang
$lease=New-BeRunCache
try {
    Push-Location -LiteralPath "$root/packages/skinned-mesh"
    try {
        $build=Invoke-BeBuildBin -Wang $wang -Root $root -Entry 'tests/TextureStreamProbe.wang' -OutDir "$($lease.FullName)/bin" -LockedGui -RequireOwnership -SlotWaitSeconds 30 -TimeoutSeconds 180 -ExtraArgs @('--backend','native','--no-plugins')
    } finally {Pop-Location}
    Push-Location -LiteralPath $lease.FullName
    try {
        $cpu=Invoke-BeProcess $build.Exe.FullName @() 45 -SlotWaitSeconds 30
        if ($cpu -cne 'headless slots=2 texels=3'){throw "Skin texture headless check failed: $cpu"}
        $gpu=$null
        if ($Offscreen) {
            $gpu=Invoke-BeProcess $build.Exe.FullName @('--offscreen') 45 -SlotWaitSeconds 30
            if ($gpu -cne 'offscreen slots=2 texels=3 crc=reject budget=reject retry=match restored=true'){
                throw "Skin texture upload check failed: $gpu"
            }
        }
        [ordered]@{ok=$true;cacheHit=$build.Cached;sha256=$build.Sha256;headless=$cpu;offscreen=$gpu}|ConvertTo-Json -Compress
    } finally {Pop-Location}
} finally {Close-BeRunCache $lease}
