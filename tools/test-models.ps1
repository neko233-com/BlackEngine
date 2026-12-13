#requires -Version 7.5
param([switch]$Installed)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$engine=Split-Path $PSScriptRoot
$out=[IO.Directory]::CreateDirectory("$engine/build/model-tests/$([guid]::NewGuid().ToString('N'))").FullName
$scene="$out/scene.json"
$model="$out/模型 甲/飞行.glb"
[void][IO.Directory]::CreateDirectory((Split-Path $model))
Copy-Item -LiteralPath "$engine/assets/models/orbit.glb" -Destination $model
$base=Get-Content -Raw -LiteralPath "$engine/assets/models.scene.json" | ConvertFrom-Json -AsHashtable
$base.nodes=@($base.nodes[1])
$base.nodes[0].mesh='模型 甲/飞行.glb'
$base.nodes[0].Remove('meshIndex')
$base.Remove('behavior')
function Save { $base | ConvertTo-Json -Depth 8 -Compress | Set-Content -LiteralPath $scene -Encoding utf8NoBOM }
function Reject([scriptblock]$Action,[string]$Pattern) {
    $caught=$false
    try { $null=& $Action } catch {
        if ($_.Exception.Message -notmatch $Pattern) { throw }
        $caught=$true
    }
    if (!$caught) { throw "Expected rejection: $Pattern" }
    $script:negative++
}
$negative=0
Save
$first="$out/first.bemesh"
$deps=@()
& "$PSScriptRoot/cook-scene.ps1" -Scene $scene -Dependencies ([ref]$deps) -OutFile $first -Independent
if ($deps.Count -ne 1 -or [IO.Path]::GetFullPath($model) -cne $deps[0]) { throw 'Incorrect dependency' }
if ((Get-Item $first).Length -ne 84+2832*132) { throw 'Expected the first mesh only, without primitive stand-ins' }
$hash=(Get-FileHash $first).Hash
& "$PSScriptRoot/live-scene.ps1" -Scene $scene -Preview "$out/live.bemesh" -Once
if ((Get-FileHash "$out/live.bemesh").Hash -ne $hash) { throw 'Independent preview mismatch' }
$base.nodes[0].meshIndex=99
Save
Reject { & "$PSScriptRoot/cook-scene.ps1" -Scene $scene -OutFile $first } 'GLB import failed'
$base.nodes[0].meshIndex=0
foreach ($name in '../escape.glb','./a.glb','/root.glb','x\y.glb','C:/outside.glb','https://example.invalid/test.glb','nul.glb','name.glb:stream.glb','empty./a.glb') {
    $base.nodes[0].mesh=$name
    Save
    Reject { & "$PSScriptRoot/read-scene.ps1" -Scene $scene } 'Invalid model path'
}
$base.nodes[0].mesh='模型 甲/飞行.glb'
foreach ($id in -1,4096,0.1,'1',$null) {
    $base.nodes[0].meshIndex=$id
    Save
    Reject { & "$PSScriptRoot/read-scene.ps1" -Scene $scene } 'Invalid meshIndex'
}
$base.nodes[0].meshIndex=0
$base.nodes[0].mesh='cube'
Save
Reject { & "$PSScriptRoot/read-scene.ps1" -Scene $scene } 'Invalid node'
$base.nodes[0].mesh='模型 甲/飞行.glb'
Save
[IO.File]::WriteAllBytes($model,[byte[]](1,2,3))
Reject { & "$PSScriptRoot/cook-scene.ps1" -Scene $scene -OutFile $first } 'GLB import failed'
if ((Get-FileHash $first).Hash -ne $hash) { throw 'Damaged previous scene' }
# Dense binary validation: every float position including each of the three vertices.
$payload=[IO.File]::ReadAllBytes($first)
$check="$PSScriptRoot/update-player.ps1"
& $check -Scene -Independent -ValidatePayload $payload
foreach ($index in (0..53)+@(($payload.Length/4-1))) {
    $bad=$payload.Clone()
    [BitConverter]::GetBytes([single]::NaN).CopyTo($bad,[int]($index*4))
    Reject { & $check -Scene -ValidatePayload $bad } 'Invalid float'
}
foreach ($vertex in 0,1,2) {
    foreach ($v in -1,1.25,[single]::Epsilon) {
        $bad=$payload.Clone()
        [BitConverter]::GetBytes([single]$v).CopyTo($bad,(27+11*$vertex)*4)
        Reject { & $check -Scene -ValidatePayload $bad } 'Invalid RGB'
    }
}
# The entire stream, not just min/max and the first vertex, determines required depth.
foreach ($index in 31,42,53) { [BitConverter]::GetBytes([single]515).CopyTo($payload,$index*4) }
$required=0
& $check -Scene -ValidatePayload $payload -LayerCount ([ref]$required)
if ($required -ne 64) { throw 'Incorrect texture count' }
Reject { & $check -Scene -Independent -ValidatePayload $payload } 'Multi-layer'
$graph="$engine/assets/models.graph.json"
$plan=& "$PSScriptRoot/cook-graph.ps1" -Graph $graph -Cache "$out/cache"
$hit=& "$PSScriptRoot/cook-graph.ps1" -Graph $graph -Cache "$out/cache"
if ($plan.Cooked.Count -ne 4 -or $hit.Cooked.Count -or $hit.Reused.Count -ne 4) { throw 'Graph cache miss' }
foreach ($name in 'orbit','lunar') {
    if (!$hit.Inputs.ContainsKey((Get-Item "$engine/assets/models/$name.glb").FullName)) { throw 'Missing nested model input' }
}
$stream=[IO.File]::ReadAllBytes($hit.Assets['arena'].Path)
$times=@(foreach ($i in 1..6) { (Measure-Command { & $check -Scene -ValidatePayload $stream }).TotalMilliseconds })
"Scene validation ms (in-process, not frame time): $times"
if ($Installed) {
    & "$PSScriptRoot/verify-player-texture.ps1" -Scene "$engine/assets/models.scene.json" -Installed
    & "$PSScriptRoot/verify-player-texture.ps1" -Texture "$engine/assets/warm.layers.json" -Installed
    & "$PSScriptRoot/verify-player-texture.ps1" -Audio "$engine/assets/player.audio.json" -Installed
}
"PASS models: $negative negative checks, dependency tracking, standalone model, last good, cached cooking, installed=$Installed; $out"
