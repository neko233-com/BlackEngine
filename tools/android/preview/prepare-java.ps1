#requires -Version 7.5
# The ordinary Java compiler inputs contain neither the button nor a JNI declaration.
param([Parameter(Mandatory)][string]$Work)
$ErrorActionPreference='Stop'
function Insert-Once([string]$Text,[string]$Marker,[string]$Replacement) {
    if ($Text.Split($Marker).Length -ne 2) { throw "Missing or ambiguous Android comparison hook: $Marker" }
    $Text.Replace($Marker,$Replacement)
}
$activity=[IO.File]::ReadAllText("$PSScriptRoot/../PlayerActivity.java")
$activity=Insert-Once $activity 'private PlayerControls controls;' @'
private PlayerControls controls;
    private volatile CodePreview comparison;
'@
$activity=Insert-Once $activity 'layout.addView(controls);' @'
layout.addView(controls);
            comparison = new CodePreview(this, layout);
'@
$activity=Insert-Once $activity 'int before = (int)game.poses[0];' @'
if (comparison != null) comparison.apply(game, game.handle, width, height);
            int before = (int)game.poses[0];
'@
$game=[IO.File]::ReadAllText("$PSScriptRoot/../PlayerGame.java")
$game=Insert-Once $game 'private long handle, fraction;' 'long handle; private long fraction;'
[IO.File]::WriteAllText("$Work/PlayerActivity.java",$activity)
[IO.File]::WriteAllText("$Work/PlayerGame.java",$game)
"$Work/PlayerActivity.java"
"$Work/PlayerGame.java"
"$PSScriptRoot/CodePreview.java"
