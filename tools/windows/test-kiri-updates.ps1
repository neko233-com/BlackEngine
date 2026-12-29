#requires -Version 7.7
# One PE, one ephemeral Kiri container. The host verifies D3D12 selection.
# Wine executes the same data, migration and clock checks as the game runtime.
[CmdletBinding()]
param([string]$WangExe=$env:WANG_EXE,[string]$Image='blackengine-kiri-windows:local')
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
. "$root/editor/tools/resolve-compiler.ps1"
$wang=Resolve-PublishedEditorCompiler $WangExe
$compilerDigest=Get-BeSha256File $wang
if($Image -cnotmatch '\A[a-z0-9][a-z0-9./:_-]*\z'){throw 'Expected a local Kiri image reference'}
$docker=(Get-Command docker -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
$timer=[Diagnostics.Stopwatch]::StartNew()
$route=& "$PSScriptRoot/graphics.ps1" -Backend auto
if($route.Id -cne 'd3d12' -or $route.Surface -cne 'DXGI' -or $route.FeatureLevel -cne '12_0'){
    throw 'Windows Player must use Direct3D 12 and hardware DXGI'
}
$refused=$false
try{$null=& "$PSScriptRoot/graphics.ps1" -Backend wgl}
catch{if($_.Exception.Message -notlike 'Windows Player requires D3D12*'){throw};$refused=$true}
if(!$refused){throw 'Windows graphics route accepted WGL'}

# Keep only this PE visible to Wine. Keep the original tests in their own
# namespaces and import them from a single named executable entry point.
$null=[IO.Directory]::CreateDirectory("$root/build")
$build=Get-Item -LiteralPath "$root/build" -Force
if(!$build.PSIsContainer -or $build.LinkType){throw 'Expected an unlinked build directory'}
$token=[guid]::NewGuid().ToString('N')
$stage=[IO.Directory]::CreateDirectory((Join-Path $build.FullName "kiri-windows-updates-$token")).FullName
$owner=Join-Path $stage '.be-owner'
[IO.File]::WriteAllText($owner,$token)
try {
    $tests=[ordered]@{
        BuildProfiles=@('ReadTargetProfiles','RejectBadProfiles','RendererProfiles')
        CinematicPlayback=@('GameplaySignalAndActorSnapshot','ReloadPreservesRelativePlayhead','ReloadPreservesWaitingSignal','ReloadRejectsChangesToDeliveredCues')
        LivePresentation=@('StagedPresentationAssetsCommitTogetherAtCurrentTick','InvalidStaleAndIncompatibleChangesLeaveLiveStateIntact','ProjectExtensionCanBeInstalledRevisedAndRemovedAtRuntime')
        PresentationFeed=@('VerifyProjectAndChannelBeforeReadingAssets','CommitRequiresDurableReceiptAndOfflineRestoreIsSeparate')
        PresentationClock=@('DisplayRatesDoNotRoundAwayFractionalPeriods','NewDisplayAndSuspendDoNotAccumulateFrameDebt')
        SignedPlayerCode=@('SignedPlayerFeedRequiresAnExplicitHttpsEndpoint','SignedPlayerProfileSeparatesDisabledFromInvalid')
    }
    $imports=[Collections.Generic.List[string]]::new()
    $calls=[Collections.Generic.List[string]]::new()
    foreach($module in $tests.Keys){
        $test=Get-Item -LiteralPath "$root/tests/$module.test.wang"
        if($test.LinkType){throw "Expected an unlinked $module test"}
        $body=[IO.File]::ReadAllText($test.FullName).Replace('import "../src/','import "../../src/')
        $body=[regex]::Replace($body,'(?m)^@Test(?:\([^\r\n]*\))?\s+fn\s+','pub fn ')
        foreach($case in $tests[$module]){
            if(!$body.Contains("pub fn $case()")){throw "Missing targeted Windows case $module.$case"}
            $calls.Add("    suite$module.$case();")
        }
        [IO.File]::WriteAllText("$stage/$module.wang",$body)
        $imports.Add(('import "{0}.wang" as suite{0};' -f $module))
    }
    $marker="BE_KIRI_WIN64_PASS $($calls.Count)"
    $entry=Join-Path $stage 'LiveUpdateProbe.wang'
    $program=@($imports)+@('@Version("1")','fn main(){')+@($calls)+@(('    Io.Println("{0}");' -f $marker),'}')
    [IO.File]::WriteAllLines($entry,[string[]]$program)
    $out=[IO.Directory]::CreateDirectory("$stage/bin").FullName
    $null=Invoke-BeProcess $wang @('check',$entry,'--ownership') 60 -SlotWaitSeconds 30
    $null=Invoke-BeProcess $wang @('build-bin',$entry,'--target','windows','--backend','native','--no-plugins','-o',$out) 120 -SlotWaitSeconds 30
    if((Get-BeSha256File $wang) -cne $compilerDigest){throw 'Compiler changed while building the Kiri Windows probe'}
    $programs=@(Get-ChildItem -LiteralPath $out -Filter '*.exe' -File)
    if($programs.Count -ne 1 -or $programs[0].LinkType){throw 'Expected a single Windows executable'}
    $file=$programs[0].FullName
    $stream=[IO.File]::OpenRead($file)
    $reader=[Reflection.PortableExecutable.PEReader]::new($stream)
    try{
        if($reader.PEHeaders.CoffHeader.Machine -ne 'Amd64' -or $reader.PEHeaders.PEHeader.Magic -ne 'PE32Plus'){
            throw 'Expected a Windows x64 PE32+ executable'
        }
    }finally{$reader.Dispose();$stream.Dispose()}
    $sha=Get-BeSha256File $file
    [IO.File]::Move($file,"$stage/update.exe")
    $verify=@'
set -eu
test "$(uname -m)" = x86_64
cp /probe/update.exe /tmp/update.exe
cd /tmp
export WINEDEBUG=-all WINEPREFIX=/tmp/wine WINEARCH=win64
if command -v wine64-stable >/dev/null; then
    exec wine64-stable 'Z:\tmp\update.exe'
elif command -v wine64 >/dev/null; then
    exec wine64 'Z:\tmp\update.exe'
else
    exec /usr/lib/wine/wine64 'Z:\tmp\update.exe'
fi
'@
    $arguments=@('--context','kiri','run','--rm','--pull','never','--network','none','--platform','linux/amd64',
        '--mount',"type=bind,source=$stage/update.exe,target=/probe/update.exe,readonly",$Image,'sh','-ec',$verify)
    $log=@(Invoke-BeProcess $docker $arguments 100 -SlotWaitSeconds 30)
    if(@($log | Where-Object {$_.Trim() -ceq $marker}).Count -ne 1){throw "Wine did not run every Windows update test. $($log | Select-Object -Last 4)"}
    $proof=[ordered]@{ok=$true;target='windows-x64';runtime='kiri-wine64';machine='AMD64';renderer=$route.Id
        rendererProof='route-only';compilerSha256=$compilerDigest;peSha256=$sha;cases=$calls.Count;marker=$marker
        suites=@($tests.Keys);gpuReadback=$false;publisherSdk=$false;elapsedMs=$timer.ElapsedMilliseconds}
} finally {
    if((Get-Item -LiteralPath $stage -Force).LinkType -or [IO.File]::ReadAllText($owner) -cne $token){
        throw 'The Windows update probe no longer owns its staging directory'
    }
    [IO.Directory]::Delete($stage,$true)
}
$proof|ConvertTo-Json -Compress
