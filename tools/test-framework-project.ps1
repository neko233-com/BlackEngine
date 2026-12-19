#requires -Version 7.5
# Create and edit only disposable projects. Re-stage to prove player builds
# take local changes rather than resolving the upstream framework again.
param([string]$FrameworkRoot="$PSScriptRoot/../../Framework233-BlackEngine")
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$wangName=if ($IsWindows) { 'wang.exe' } else { 'wang' }
$cli=if ($env:WANG_EXE) { $env:WANG_EXE } else { "$PSScriptRoot/../../wang/target/release/$wangName" }
$root=[IO.Directory]::CreateDirectory("$PSScriptRoot/../build/framework-project/$([guid]::NewGuid().ToString('N'))").FullName
function Test-Wang([string]$Path) {
    & $cli test $Path
    if ($LASTEXITCODE) { throw "Interpreter failed: $Path" }
    & $cli test $Path --native
    if ($LASTEXITCODE) { throw "Native failed: $Path" }
}
foreach ($template in 'demo2d','demo3d') {
    $project="$root/$template 本地"
    & "$PSScriptRoot/new-framework-game.ps1" -Template $template -Project $project -FrameworkRoot $FrameworkRoot
    & $cli check "$project/src/gameplay.wang"
    if ($LASTEXITCODE) { throw 'Invalid gameplay source' }
    Push-Location -LiteralPath $project
    try {
        # The upstream 3D suite reads the three shots produced by its entry point.
        if ($template -eq 'demo3d') {
            [void][IO.Directory]::CreateDirectory("$project/build/shots")
            & $cli run src/main.wang
            if ($LASTEXITCODE) { throw 'Failed to generate 3D shot fixtures' }
        }
        Test-Wang tests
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
@Test
fn project_copy() {
    let session = player.project_create();
    AssertEq(player.project_frame(session, 0, 0).Get(4), $spawn);
    Assert(player.project_frame(session, 1, 2).Get(4) $op $spawn);
    AssertEq(player.project_frame(session, 1, 128).Get(4), $spawn);
}
"@
        [IO.File]::WriteAllText("$stage/src/copy.test.wang",$probe)
    }
    # Even after the edit the old stage must still execute the prior version.
    foreach ($change in 'mirrored','custom') { Test-Wang "$root/$template-$change/src/copy.test.wang" }
}
"PASS: 2D and 3D project tests + local edit + isolated stage snapshots. $root"
