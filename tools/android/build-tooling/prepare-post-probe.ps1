# Only the disposable offline test APK enables the fixed clock and all three samples.
param([Parameter(Mandatory)][string]$Work)
$ErrorActionPreference='Stop'
function Insert-Once([string]$Text,[string]$Marker,[string]$Replacement) {
    if ($Text.Split($Marker).Length -ne 2) { throw "Missing or ambiguous post probe hook: $Marker" }
    $Text.Replace($Marker,$Replacement)
}
$activity=[IO.File]::ReadAllText("$PSScriptRoot/../PlayerActivity.java")
$activity=Insert-Once $activity 'if (getIntent().getBooleanExtra("beProbe", false)) {' 'if (true) {'
$activity=Insert-Once $activity 'long now = frameTimeNanos;' 'long now = 1_000_000_000L + frame * 16_666_667L;'
$activity=Insert-Once $activity 'if (game != null) controls.update(ready.poses);' @'
PostProbe.sample(this, device, frame, width, height, 0);
        if (game != null) controls.update(ready.poses);
'@
$activity=Insert-Once $activity 'if (PlayerConfig.POST) Vulkan.post(device);' @'
PostProbe.sample(this, device, frame, width, height, 1);
        if (PlayerConfig.POST) Vulkan.post(device);
        PostProbe.sample(this, device, frame, width, height, 2);
'@
[IO.File]::WriteAllText("$Work/PlayerActivity.java",$activity)
"$Work/PlayerActivity.java"
"$PSScriptRoot/../tests/PostProbe.java"
