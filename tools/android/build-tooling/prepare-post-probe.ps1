# Only called for a dedicated offline test APK. Neither the synthetic clock nor
# the three readbacks is present in an ordinary player or an AAB.
param([Parameter(Mandatory)][string]$Work)
$ErrorActionPreference='Stop'
function Insert-Once([string]$Text,[string]$Marker,[string]$Replacement) {
    if ($Text.Split($Marker).Length -ne 2) { throw "Missing or ambiguous post probe hook: $Marker" }
    $Text.Replace($Marker,$Replacement)
}
$activity=[IO.File]::ReadAllText("$PSScriptRoot/../PlayerActivity.java")
$activity=Insert-Once $activity 'long now = System.nanoTime();' 'long now = 1_000_000_000L + frame * 16_666_667L;'
$activity=Insert-Once $activity 'int count = sprites.draw(game,width,height);' @'
int count = sprites.draw(game,width,height);
            PostProbe.sample(this, frame, width, height, 0);
'@
$activity=Insert-Once $activity 'glDrawArrays(GL_TRIANGLES, 0, vertexCount);' @'
glDrawArrays(GL_TRIANGLES, 0, vertexCount);
            PostProbe.sample(this, frame, width, height, 0);
'@
$activity=Insert-Once $activity 'if (PlayerConfig.POST) ((PostPass)post).draw(program);' @'
PostProbe.sample(this, frame, width, height, 1);
        if (PlayerConfig.POST) ((PostPass)post).draw(program);
        PostProbe.sample(this, frame, width, height, 2);
'@
[IO.File]::WriteAllText("$Work/PlayerActivity.java",$activity)
"$Work/PlayerActivity.java"
"$PSScriptRoot/../tests/PostProbe.java"
