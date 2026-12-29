#requires -Version 7.5
# Create and edit only disposable projects. Re-stage to prove player builds
# take local changes rather than resolving the upstream framework again.
param([string]$FrameworkRoot="$PSScriptRoot/../../Framework233-BlackEngine",[switch]$GameplayOnly)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
$cli=Get-Wang
function Test-Wang([string]$Path) {
    $case=@('test',$Path,'--strict','-j','1')
    Invoke-BeProcess $cli $case 180 -SlotWaitSeconds 30
    Invoke-BeProcess $cli ($case+@('--native','--native-cache-dir',"$PSScriptRoot/../build/native-tests")) 300 -SlotWaitSeconds 30
}
function Test-FrameworkTemplate([string]$template,[string]$root) {
    $project="$root/$template 本地"
    & "$PSScriptRoot/new-framework-game.ps1" -Template $template -Project $project -FrameworkRoot $FrameworkRoot
    Push-Location -LiteralPath $project
    try {
        Invoke-BeProcess $cli @('check','src/gameplay.wang','--ownership') 120 -SlotWaitSeconds 30
        # The upstream 3D suite reads the three shots produced by its entry point.
        if (!$GameplayOnly -and $template -eq 'demo3d') {
            [void][IO.Directory]::CreateDirectory("$project/build/shots")
            Invoke-BeProcess $cli @('run','src/main.wang') 300 -SlotWaitSeconds 30
        }
        if ($GameplayOnly) { Test-Wang 'tests/gameplay.test.wang' } else { Test-Wang tests }
    } finally { Pop-Location }
    $copy="$project/vendor/Framework233-BlackEngine/src/Lib.wang"
    $original=[IO.File]::ReadAllText($copy)
    $custom=$original.Replace('return input.InputMaskSwap(keys, a, b);','return keys;')
    if ($original -ceq $custom) { throw 'Framework facade changed: update local edit fixture' }
    $spawn=if ($template -eq 'demo3d') { '0.0' } else { '64.0' }
    foreach ($change in 'mirrored','custom') {
        if ($change -eq 'custom') { [IO.File]::WriteAllText($copy,$custom) }
        $stage="$root/$template-$change"
        [void][IO.Directory]::CreateDirectory("$stage/src")
        $entry="$stage/src/PlayerGeometry.wang"
        [IO.File]::WriteAllText($entry,'')
        & "$PSScriptRoot/stage-game.ps1" -Project $project -Stage $stage -Entry $entry -GameplayOnly
        $op=if ($change -eq 'custom') { '>' } else { '<' }
        $probe=@"
import "PlayerGeometry.wang" as player;
@Version("1")
@Test
fn ProjectCopy() {
    const session = player.project_create();
    player.project_frame(session, 0, 0);
    AssertEq(player.project_frame_value(session, 4), $spawn);
    player.project_frame(session, 1, 2);
    Assert(player.project_frame_value(session, 4) $op $spawn);
    player.project_frame(session, 1, 128);
    AssertEq(player.project_frame_value(session, 4), $spawn);
}
"@
        [IO.File]::WriteAllText("$stage/src/Copy.test.wang",$probe)
    }
    # Even after the edit the old stage must still execute the prior version.
    foreach ($change in 'mirrored','custom') {
        Push-Location -LiteralPath "$root/$template-$change"
        try { Test-Wang 'src/Copy.test.wang' } finally { Pop-Location }
    }
}
$run=New-BeRunCache
try {
    foreach ($template in 'demo2d','demo3d') { Test-FrameworkTemplate $template $run.FullName }
    "PASS: 2D and 3D project tests + local edit + isolated stage snapshots. GameplayOnly=$GameplayOnly"
} finally { Close-BeRunCache $run }
