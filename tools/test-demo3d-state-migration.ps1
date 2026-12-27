#requires -Version 7.7
# Compile two actual macOS gameplay archives and run the windowless Embed boundary.
[CmdletBinding()]
param([switch]$InteropOnly,[string]$ProtectedRuntime,[string]$OfflineSigner)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
. "$root/scripts/guard.ps1"
if (!$IsMacOS -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'Arm64') {
    throw 'This Embed interop test requires macOS arm64'
}
$wang=Get-Wang
$signed=[bool]($ProtectedRuntime -or $OfflineSigner)
if($signed){
    if(!$InteropOnly -or !$ProtectedRuntime -or !$OfflineSigner){
        throw 'Signed SDK fixture requires -InteropOnly, -ProtectedRuntime and -OfflineSigner.'
    }
    $library=(Get-Item -LiteralPath $ProtectedRuntime).FullName
    $publisher=(Get-Item -LiteralPath $OfflineSigner).FullName
    $provenance='explicit protected SDK fixture'
}else{
    $apple=& "$PSScriptRoot/apple/build-embed.ps1" -Action Status | ConvertFrom-Json
    if (!$apple.installed -and !($InteropOnly -and $apple.reason -ceq 'compiler-hash-mismatch' -and
            $apple.manifestValid -and $apple.headerValid -and $apple.hashesValid -and $apple.macosRuntime.valid)) {
        throw "Apple Embed is unavailable: $($apple.reason)"
    }
    $library=$apple.macosRuntime.path
    $provenance=$apple.reason
}
$run=New-BeRunCache
try {
    $project=Join-Path $run.FullName 'Demo3D'
    & "$PSScriptRoot/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $project -ApplicationId 'com.blackengine.checkpoint' | Out-Null
    function Build-GameModule([string]$Name) {
        $stage=Join-Path $run.FullName "$Name-player"
        [void][IO.Directory]::CreateDirectory("$stage/src")
        $entry=Join-Path $stage 'src/MacMetalPlayer.wang'
        [IO.File]::WriteAllText($entry,('@Version("1")'+"`nfn main() {}`n"))
        $out=Join-Path $run.FullName "$Name-wbc"
        $report=& "$PSScriptRoot/build-wanglib.ps1" -Action Build -Platform macos -Source $project -PlayerEntry $entry -Out $out |
            ConvertFrom-Json
        if (!$report.wbcComplete -or $report.platform -cne 'macos') { throw "Incomplete $Name gameplay archive" }
        return Join-Path $out 'gameplay.wanglib'
    }
    $old=Build-GameModule 'old'
    $gameplay=Join-Path $project 'src/gameplay.wang'
    $source=[IO.File]::ReadAllText($gameplay)
    $changed=$source.Replace('ticks * session.speed, keys','ticks * session.speed * 2, keys')
    if ($changed -ceq $source) { throw 'No gameplay implementation change in the candidate' }
    [IO.File]::WriteAllText($gameplay,$changed)
    $next=Build-GameModule 'next'
    $argsForProbe=@($library,[IO.Path]::GetRelativePath($run.FullName,$old),[IO.Path]::GetRelativePath($run.FullName,$next))
    $marker='demo3d-WBC-checkpoint-survives-v2-and-rejection'
    if($signed){
        $key=Join-Path $run.FullName 'temporary-publisher.der'
        $update=Join-Path $run.FullName 'candidate.signed-wbc'
        $pub=Join-Path $run.FullName 'publisher.public'
        $store=Join-Path $run.FullName 'accepted'
        [void][IO.Directory]::CreateDirectory($store,[IO.UnixFileMode]'UserRead, UserWrite, UserExecute')
        $openssl=(Get-Command openssl -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
        $null=Invoke-BeProcess $openssl @('genpkey','-algorithm','ED25519','-outform','DER','-out',$key) 30 -SlotWaitSeconds 25
        try{
            $null=Invoke-BeProcess $publisher @($next,$key,'com.blackengine.checkpoint','test','server','2',$update,$pub) 30 -SlotWaitSeconds 25
        }finally{[IO.File]::Delete($key)}
        $argsForProbe=@($library,[IO.Path]::GetRelativePath($run.FullName,$old),'candidate.signed-wbc','publisher.public',$store)
        $marker='demo3d-signed-WBC-preserves-live-session-and-reopens-v2'
    }
    $binary=Invoke-BeBuildBin -Wang $wang -Root $root -Entry "$root/tests/fixtures/Demo3dCheckpointProbe.wang" `
        -OutDir (Join-Path $run.FullName 'bin') -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 120 -SlotWaitSeconds 25 -RequireOwnership
    $lines=[Collections.Generic.List[string]]::new()
    Push-Location -LiteralPath $run.FullName
    try {
        Invoke-BeProcess $binary.Exe.FullName $argsForProbe 60 -SlotWaitSeconds 20 | ForEach-Object { $lines.Add($_) }
    } catch { throw "Demo3D Embed handoff failed. $_`n$($lines -join "`n")" }
    finally { Pop-Location }
    if ($lines -cnotcontains $marker) { throw "State handoff did not complete: $lines" }
    [ordered]@{ok=$true;platform='macos-arm64';interopOnly=[bool]$InteropOnly;appleProvenance=$provenance;signed=$signed;
        preserved='player, score, pickups, speed, poses';candidateAfterRejection=$true;usedNativeCodeFromUpdate=$false} | ConvertTo-Json -Compress
} finally { Close-BeRunCache $run }
