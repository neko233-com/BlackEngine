#requires -Version 7.5
param([switch]$Installed,[string]$InstalledProject="$PSScriptRoot/../build/garden-v2")
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$work = [IO.Directory]::CreateDirectory("$root/build/sprite-tests/$([guid]::NewGuid().ToString('N'))").FullName
$project = "$work/夜园 2D"
$cli = "$PSScriptRoot/templates.ps1"
$doc = & $cli -Action Create -Id demo2d -Project $project -ScenePreset gameplay | ConvertFrom-Json
if ($doc.template -cne 'demo2d' -or $doc.gameplay -cne 'src/gameplay.wang' -or
    [IO.Path]::Exists("$project/.git") -or [IO.Path]::Exists("$project/assets/models")) { throw 'Invalid project layout' }
if ((Get-FileHash "$project/assets/preview.png").Hash -cne (Get-FileHash "$root/templates/previews/sprites.png").Hash) {
    throw 'Stale preview'
}
& $cli -Action Check -Project $project
& $cli -Action Test -Project $project
& node "$PSScriptRoot/icons/sprites.mjs" $work
if ($LASTEXITCODE) { throw 'Atlas generation failed' }
$graph = "$project/assets/game.graph.json"
$cache = "$work/cache"
$plan = & "$PSScriptRoot/cook-graph.ps1" -Graph $graph -Cache $cache
foreach ($id in 'day','dusk') {
    $leaf = $plan.Assets[$id]
    $file = [IO.Path]::GetFileName($leaf.Value)
    if ((Get-FileHash $leaf.Value).Hash -cne (Get-FileHash "$work/$file").Hash) { throw "Stale atlas: $file" }
    $data = [IO.File]::ReadAllBytes($leaf.Path)
    & "$PSScriptRoot/update-player.ps1" -ValidatePayload $data -Texture -Sprites
    if ($data.Length -ne 1048588 -or [BitConverter]::ToUInt32($data,12) -ne [uint32]::MaxValue) { throw 'Sprite atlas layout' }
}
if ($plan.Assets.day.Digest -eq $plan.Assets.dusk.Digest) { throw 'Missing night variant' }
$impact = & "$PSScriptRoot/read-graph.ps1" -Graph $graph -Impact dusk
if (@($impact).Count -ne 1 -or $impact -cne 'root night') { throw 'Unexpected dependencies' }
& "$PSScriptRoot/live-graph.ps1" -Project $project -AssetGroup night -MaxCommits 1 -CookCache $cache
$atlas = "$project/assets/sprites.png"
[IO.File]::Copy("$project/assets/sprites-night.png",$atlas,$true)
$changed = & "$PSScriptRoot/cook-graph.ps1" -Graph $graph -Cache $cache
if ($changed.Cooked.Count -gt 1 -or ($changed.Cooked.Count -and $changed.Cooked[0] -ne 'day') -or
    $changed.Assets.day.Digest -ne $plan.Assets.dusk.Digest) { throw 'Stale or unnecessary atlas reimport' }
# A preview is a valid PNG, but not an atlas. Neither packaging nor Live may activate it.
[IO.File]::Copy("$project/assets/preview.png",$atlas,$true)
function Reject([scriptblock]$Run) {
    try { $null = & $Run }
    catch { if ($_.Exception.Message -match 'Sprites require a 512x512 BTX1 atlas') { return }; throw }
    throw 'Accepted invalid atlas'
}
Reject { & "$PSScriptRoot/player.ps1" ios -Project $project -OutDir "$work/invalid" }
Reject { & "$PSScriptRoot/live-graph.ps1" -Project $project -MaxCommits 1 -CookCache $cache }
[IO.File]::Copy("$work/sprites.png",$atlas,$true)
if ($Installed) {
    $verify = "$PSScriptRoot/verify-player-texture.ps1"
    & $verify -Texture $atlas -Project $InstalledProject -Installed
    & $verify -Scene "$project/assets/main.scene" -Tint $plan.Selected.rgb -Project $InstalledProject -Installed
    & $verify -Audio "$project/assets/player.audio.json" -Project $InstalledProject -Installed
}
"PASS sprite project: both atlases reproducible; scoped reimport; package and Live reject wrong dimensions; installed=$Installed; $work"
