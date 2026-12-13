#requires -Version 7.5
param([switch]$Installed,[string]$InstalledProject="$PSScriptRoot/../build/islands")
$ErrorActionPreference = 'Stop'
$engine = Split-Path $PSScriptRoot
$work = [IO.Directory]::CreateDirectory("$engine/build/gameplay/$([guid]::NewGuid().ToString('N'))").FullName
$dir = "$work/星岛 3D"
$cli = "$PSScriptRoot/templates.ps1"
$negative=0
function Reject([scriptblock]$Case,[string]$Reason) {
    try { $null = & $Case }
    catch {
        if ($_.Exception.Message -notmatch $Reason) { throw }
        $script:negative++
        return
    }
    throw "Missing rejection: $Reason"
}
Reject { & $cli -Action Create -Project $dir -ScenePreset gameplay } 'requires -Id'
$project = & $cli -Action Create -Id demo3d -Project $dir -ScenePreset gameplay | ConvertFrom-Json
if ($project.gameplay -cne 'src/gameplay.wang' -or $project.name -cne '星岛 3D') { throw 'Gameplay manifest' }
if ((Get-FileHash "$dir/assets/preview.png").Hash -ne (Get-FileHash "$engine/templates/previews/gameplay.png").Hash) { throw 'Preview' }
$scene = "$dir/assets/main.scene"
$inspect = "$PSScriptRoot/read-scene.ps1"
$actors = & $inspect $scene -InspectActors | ConvertFrom-Json
if ($actors.Count -ne 19 -or (@($actors.actor | Sort-Object -Unique) -join ',') -ne '1,2,3,4') { throw 'Actor bindings' }
& $cli -Action Check -Project $dir
& $cli -Action Test -Project $dir
$plan = & "$PSScriptRoot/cook-graph.ps1" -Graph "$dir/assets/game.graph.json" -Cache "$work/cache"
$stream = [IO.File]::ReadAllBytes($plan.Assets.arena.Path)
$validate = "$PSScriptRoot/update-player.ps1"
$depth = 0
& $validate -Scene -ValidatePayload $stream -LayerCount ([ref]$depth)
if ($depth -ne 2 -or $stream.Length -ne 84 + 132 * 21678) { throw 'Geometry size or layer count' }
$all = @{}
for ($i = 31; $i * 4 -lt $stream.Length; $i += 33) {
    $code = [int][BitConverter]::ToSingle($stream,$i*4)
    $slot = $code -shr 10
    $all[$slot] = 1 + $all[$slot]
}
if ($all.Count -ne 5 -or $all[1] -lt 10000 -or $all[2] -ne $all[3] -or $all[3] -ne $all[4]) { throw 'Cooked binding count' }
foreach ($code in -1,2,255,516,1024,1025,1279,1280.25,1540,16384,16900,17664,16777215) {
    foreach ($offset in 31,42,53) { [BitConverter]::GetBytes([single]$code).CopyTo($stream,4*$offset) }
    Reject { & $validate -Scene -ValidatePayload $stream } 'material code'
}
foreach ($offset in 31,42,53) { [BitConverter]::GetBytes([single]16899).CopyTo($stream,4*$offset) }
& $validate -Scene -ValidatePayload $stream -LayerCount ([ref]$depth)
if ($depth -ne 64) { throw 'Actor 16 layer 64 failed' }
[BitConverter]::GetBytes([single]15875).CopyTo($stream,4*53)
Reject { & $validate -Scene -ValidatePayload $stream } 'Mixed material'
$text=[IO.File]::ReadAllText($scene)
foreach ($bad in '17','-1','0.5','"2"','null','true') {
    [IO.File]::WriteAllText($scene,$text.Replace('"actor":1','"actor":'+$bad))
    Reject { & $inspect $scene } 'Invalid actor'
}
[IO.File]::WriteAllText($scene,$text)
Reject { & "$PSScriptRoot/player.ps1" windows -Graph "$dir/assets/game.graph.json" -Project $dir } 'cannot be combined'
Reject { & "$PSScriptRoot/live-graph.ps1" -Project $dir -Player bad -MaxCommits 1 } 'cannot be combined'
& "$PSScriptRoot/live-graph.ps1" -Project $dir -MaxCommits 1 -CookCache "$work/cache"
[IO.File]::Move("$dir/src/gameplay.wang","$dir/src/inactive.wang")
try {
    Reject { & $cli -Action Build -Project $dir } 'refusing software fallback'
    Reject { & "$PSScriptRoot/player.ps1" ios -Project $dir } 'Missing src/gameplay'
} finally { [IO.File]::Move("$dir/src/inactive.wang","$dir/src/gameplay.wang") }
if ($Installed) {
    & "$PSScriptRoot/verify-player-texture.ps1" -Scene $scene -Project $InstalledProject -Installed
    & "$PSScriptRoot/verify-player-texture.ps1" -Texture "$dir/assets/warm.layers.json" -Project $InstalledProject -Installed
    & "$PSScriptRoot/verify-player-texture.ps1" -Audio "$dir/assets/player.audio.json" -Project $InstalledProject -Installed
}
"PASS gameplay: $negative rejections; $($all[1]) hero triangles; installed=$Installed; $dir"
