#requires -Version 7.5
# Called only by the disposable authoring probes. Build by project, never by
# passing an explicit Scene override that could conceal a broken entry point.
param(
    [Parameter(Mandatory)][string]$Engine,
    [Parameter(Mandatory)][string]$Project,
    [Parameter(Mandatory)][string]$Evidence,
    [switch]$Night
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
if (!(Test-Path -LiteralPath "$Project/.editor-disposable" -PathType Leaf)) { throw 'Expected disposable authoring project' }
$groupArgs=@{}
if ($Night) { $groupArgs.AssetGroup='night' }
$plan=& "$Engine/tools/project-graph.ps1" -Project $Project @groupArgs
$scene=(Get-Item -LiteralPath "$Project/assets/main.scene").FullName
if ($plan.MainScene -ne $scene) { throw 'Project did not bind assets/main.scene' }
$saved=(Get-FileHash -LiteralPath $scene).Hash
$targets='windows','android','web','ios'
$results=$targets | ForEach-Object -Parallel {
    $target=$_
    $flags=@()
    if ($using:Night) { $flags+=@('-AssetGroup','night') }
    if ($target -eq 'windows') { $flags+=@('-GraphicsBackend','d3d12') }
    $dir="$using:Evidence/players/$target"
    & pwsh -NoProfile -File "$using:Engine/tools/player.ps1" $target -Project $using:Project -OutDir $dir @flags *> "$using:Evidence/$target.log"
    if ($LASTEXITCODE) { throw "$target build failed: $using:Evidence/$target.log" }
    $target
} -ThrottleLimit 4
if (@($results).Count -ne $targets.Count -or (Get-FileHash -LiteralPath $scene).Hash -ne $saved) { throw 'Build failure or scene changed' }
$verify=@{ Project=$Project; Dist="$Evidence/players"; Summary=$true }
$report=& "$Engine/tools/verify-player-texture.ps1" @verify -Scene $scene -Tint $plan.MainTint -AdditionalMain:$Night
if ($report.copies -ne $targets.Count -or $report.format -cne 'BE2') { throw 'Incomplete player readback' }
if ($Night) {
    $selected=& "$Engine/tools/verify-player-texture.ps1" @verify -Scene $plan.Selected.scene -Tint $plan.Selected.rgb
    if ($selected.copies -ne $targets.Count -or $selected.sha256 -eq $report.sha256) { throw 'Expected distinct night and mandatory main resources' }
    $report.night=$selected
}
$report
