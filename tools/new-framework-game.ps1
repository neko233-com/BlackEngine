#requires -Version 7.5
# Optional mirrored-controls example. Never run this tool on an existing project.
param([Parameter(Mandatory)][string]$Project,
      [ValidateSet('demo2d','demo3d')][string]$Template='demo3d',
      [string]$FrameworkRoot="$PSScriptRoot/../../Framework233-BlackEngine",
      [string]$ApplicationId)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$Project=[IO.Path]::GetFullPath($Project)
if ([IO.Path]::Exists($Project)) { throw 'Choose a new project directory' }
$tool=(Get-Item -LiteralPath "$FrameworkRoot/tools/framework.ps1").FullName
$opts=@{}
if ($PSBoundParameters.ContainsKey('ApplicationId')) { $opts.ApplicationId=$ApplicationId }
$info=& "$PSScriptRoot/templates.ps1" -Action Create -Id $Template -ScenePreset gameplay -Project $Project @opts
$null=& $tool -Project $Project -Action Install
$src="$Project/src/gameplay.wang"
$test="$Project/tests/gameplay.test.wang"
$code=[IO.File]::ReadAllText($src)
$checks=[IO.File]::ReadAllText($test)
# Only rewrite the public entry. The 2D Session.Advance method also takes ticks and keys.
$owner=if ($Template -eq 'demo3d') { 'session' } else { 'p' }
$field=if ($Template -eq 'demo3d') { 'poses' } else { 'info' }
$frame="pub fn frame($($owner): Session, ticks: int64, keys: int64) {"
if (!$code.Contains('pub fn FrameApiVersion() -> int64 { return 2; }') -or
    $code.Split($frame).Length -ne 2 -or !$checks.Contains('play.frame(')) { throw 'Unexpected gameplay template' }
$entry=$frame.Replace('keys: int64','physical: int64')
$game=$code.Replace($frame,"$entry`n    const keys = fw.InputMaskSwap(physical, 1, 2);`n    Assert(keys >= 0);")
[IO.File]::WriteAllText($src,"import fw;`n"+$game)
# The original gameplay tests express logical positions. Drive those positions
# using the new physical controls; keep all movement and reset assertions.
$checks=[regex]::Replace($checks,'(play\.frame\(\w+, \d+, )(2|37)\);',{
    param($match)
    $physical=if ($match.Groups[2].Value -eq '2') { 1 } else { 38 }
    $match.Groups[1].Value + $physical + ');'
})
$spawn=if ($Template -eq 'demo3d') { '0.0' } else { '64.0' }
$checks+=@"

@Test
fn MirroredControls() {
    const p = play.start(1);
    const pose = p.$field;
    play.frame(p, 1, 2);
    Assert(pose.Get(4) < $spawn);
    play.frame(p, 1, 128);
    play.frame(p, 1, 1);
    Assert(pose.Get(4) > $spawn);
    play.frame(p, 1, 128);
    play.frame(p, 1, 3);
    AssertEq(pose.Get(4), $spawn);
}
"@
[IO.File]::WriteAllText($test,$checks+[char]10)
$info
