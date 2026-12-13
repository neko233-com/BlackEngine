#requires -Version 7.5
using namespace System.Security.Cryptography
param([switch]$WebExport)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path $PSScriptRoot
$out = [IO.Directory]::CreateDirectory("$root/build/scene-empty/$([guid]::NewGuid().ToString('N'))").FullName
$reader = "$PSScriptRoot/read-scene.ps1"
$cook = "$PSScriptRoot/cook-scene.ps1"
$player = "$PSScriptRoot/player.ps1"
$scene = "$out/main.scene"
$preview = "$out/live.bemesh"
$nothing = 'Scene requires at least one renderable node'
$negative = 0
function Save($rows,$file=$scene) {
    $doc = Get-Content "$root/assets/player.scene.json" -Raw | ConvertFrom-Json -AsHashtable
    $doc.nodes = $rows
    $doc | ConvertTo-Json -Depth 8 -Compress | Set-Content -LiteralPath $file -Encoding utf8NoBOM
}
function Digest($file) { (Get-FileHash -LiteralPath $file).Hash }
function Expect([bool]$ok,[string]$reason) { if (!$ok) { throw $reason } }
function Reject([scriptblock]$action,[string]$pattern) {
    try { $null=& $action }
    catch {
        if ($_.Exception.Message -notmatch $pattern) { throw }
        $script:negative++
        return
    }
    throw "Expected rejection: $pattern"
}

# No parent key anywhere: verify that the standalone primitive emitter cannot
# accidentally convert an empty leaf into geometry, a layer or a spinning actor.
$leaf = @{id=1;name='Anchor';mesh='empty';position=@(0,0,0);scale=@(1,1,1);actor=16}
$cube = @{id=4;name='Cube';mesh='cube';position=@(2,1,-1);scale=@(1,1,1);rgb='836FFF'}
Save @($leaf,$cube)
Save @($cube) "$out/cube.scene"
& $cook -Scene "$out/cube.scene" -OutFile "$out/cube.bemesh"
& $cook -Scene $scene -Independent -OutFile $preview
$first = Digest "$out/cube.bemesh"
Expect ((Digest $preview) -ceq $first) 'Empty root leaf changed geometry'
Expect ((& $reader $scene -InspectActors) -ceq '[]') 'Empty actor created a binding'
if ($WebExport) {
    & $player web -Scene $scene -OutDir "$out/standalone"
    Expect ((Digest "$out/standalone/base.bemesh") -ceq $first) 'Standalone build did not filter empty leaf'
}

# Empty-only scenes are valid documents but cannot form a BE2 payload.
Save @($leaf)
Expect ((& $reader $scene).nodes.Count -eq 1) 'Empty scene cannot be authored'
Reject { & $cook -Scene $scene -OutFile $preview } $nothing
Reject { & "$PSScriptRoot/live-scene.ps1" -Scene $scene -Preview $preview -Once } $nothing
Reject { & $player web -Scene $scene -OutDir "$out/standalone" } $nothing
Expect ((Digest $preview) -ceq $first) 'Rejected edit replaced the last usable preview'
if ($WebExport) { Expect ((Digest "$out/standalone/base.bemesh") -ceq $first) 'Rejected build changed web output' }
foreach ($field in 'rgb','meshIndex','layer','spin','tint') {
    $bad=$leaf.Clone(); $bad[$field]=if ($field -eq 'rgb') { 'FFFFFF' } elseif ($field -eq 'meshIndex') { 0 } else { $false }
    Save @($bad)
    Reject { & $reader $scene } "Empty node 1 cannot specify $field"
    $bad[$field]=$null
    Save @($bad)
    Reject { & $reader $scene } "Empty node 1 cannot specify $field"
}
foreach ($field in 'name','id','position','scale') {
    $bad=$leaf.Clone(); $bad.Remove($field)
    Save @($bad)
    Reject { & $reader $scene } 'Invalid|Expected'
}
Save @($leaf,(@{parent=1}+$cube))
Reject { & $reader $scene } 'actor mismatch'
Save @($leaf,(@{parent=1;actor=16;spin=$true}+$cube))
Reject { & $reader $scene } 'spinning'

# Empty -> empty -> GLB, and a primitive sibling under the first parent.
# Quarter turns cancel on the inner group; ID 1 must NOT inherit spin.
Copy-Item "$root/assets/models/orbit.glb" "$out/orbit.glb"
$quarter = [Math]::PI / 2
$rig = @{id=1;name='Rig';mesh='empty';position=@(10,1,20);scale=@(2,3,2);yaw=$quarter;actor=2}
$socket = @{id=0;name='Socket';mesh='empty';position=@(1,2,3);scale=@(0.5,2,0.5);yaw=-$quarter;actor=2;parent=1}
$model = @{id=3;name='Model';mesh='orbit.glb';rgb='55AA44';position=@(1,1,0);scale=@(1,0.5,1);actor=2;parent=0}
Save @($rig,$socket,$model,(@{parent=1;actor=2}+$cube))
$before=Digest $scene
$local=& $reader $scene
$world=& $reader $scene -WorldSpace
Expect ($local.nodes[2].parent -eq 0 -and $world.nodes.Count -eq 4) 'Missing empty group or local ancestry'
Expect (($world.nodes[1].position -join ',') -ceq '16,7,18' -and ($world.nodes[1].scale -join ',') -ceq '1,6,1') 'Empty group not resolved'
foreach ($field in 'rgb','color','meshIndex','layer','spin','tint') {
    Expect (!$world.nodes[0].Contains($field)) "Synthesized renderer field: $field"
}
$actors=& $reader $scene -InspectActors | ConvertFrom-Json
Expect (($actors.id -join ',') -ceq '3,4') 'Wrong actor bindings'
$models=& $reader $scene -InspectModels | ConvertFrom-Json
Expect ($models.id -eq 3) 'Wrong GLB bindings'
$flatModel=$model.Clone();$flatModel.Remove('parent')
$flatModel.position=@(17,13,18); $flatModel.scale=@(1,3,1)
$flatCube=$cube.Clone(); $flatCube.actor=2
$flatCube.position=@(8,4,16); $flatCube.scale=@(2,3,2); $flatCube.yaw=$quarter
Save @($flatModel,$flatCube) "$out/flat.scene"
& $cook -Scene "$out/flat.scene" -OutFile "$out/flat.bemesh"
& "$PSScriptRoot/live-scene.ps1" -Scene $scene -Preview $preview -Once
Expect ((Digest $preview) -ceq (Digest "$out/flat.bemesh") -and (Digest $scene) -ceq $before) 'GLB or primitive pose mismatch'

# Real template, not an isolated graph: keep every existing actor and add a
# translated non-rendering group. Compare the signed update to manual flattening.
$project="$out/Empty QA"
$null=& "$PSScriptRoot/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $project
$plan=& "$PSScriptRoot/project-graph.ps1" -Project $project
$main=$plan.MainScene
$sceneDoc=Get-Content $main -Raw | ConvertFrom-Json -AsHashtable
$original=$sceneDoc.nodes
$anchor=@{id=100;name='Group';mesh='empty';position=@(1,0,0);scale=@(1,1,1)}
$prop=$cube.Clone(); $prop.id=101; $prop.parent=100
$sceneDoc.nodes=$original+@($anchor,$prop)
function Write-Main { $sceneDoc | ConvertTo-Json -Depth 8 -Compress | Set-Content -LiteralPath $main -Encoding utf8NoBOM }
function Flat-Mesh([int]$x,[string]$tint='') {
    $copy=$sceneDoc.Clone()
    $m=$prop.Clone(); $m.Remove('parent'); $m.position=@($x,1,-1)
    $copy.nodes=$original+@($m)
    $copy | ConvertTo-Json -Depth 8 -Compress | Set-Content "$project/assets/flat.scene" -Encoding utf8NoBOM
    $argsMap=@{}
    if ($tint) { $argsMap.Tint=$tint }
    & $cook -Scene "$project/assets/flat.scene" -OutFile "$out/expected.bemesh" @argsMap | Out-Null
    Digest "$out/expected.bemesh"
}
Write-Main
if ($WebExport) {
    & $player web -Project $project -AssetGroup main -OutDir "$out/web"
    Expect ((Digest "$out/web/base.bemesh") -ceq (Flat-Mesh 3 $plan.MainTint)) 'Packaged project mesh mismatch'
}
$key=[ECDsa]::Create([ECCurve+NamedCurves]::nistP256)
try {
    $release=@{Signer=$key;Project=$project;CookCache="$out/cache";OutDir="$out/feed"}
    $client=@{ApplicationId=(& "$PSScriptRoot/player-identity.ps1" -Project $project).applicationId;Cache="$out/client";PublicKey="$out/public.der"}
    [IO.File]::WriteAllBytes($client.PublicKey,$key.ExportSubjectPublicKeyInfo())
    & "$PSScriptRoot/publish-bundle.ps1" @release -Version 1
    & "$PSScriptRoot/update-bundle.ps1" @client -SourceDir "$out/feed"
    $manifest=Digest "$out/feed/bundle.txt"
    $sceneDoc.nodes=@($anchor); Write-Main
    Reject { & "$PSScriptRoot/publish-bundle.ps1" @release -Version 2 } $nothing
    Expect ((Digest "$out/feed/bundle.txt") -ceq $manifest) 'Empty-only scene replaced release'
    $anchor.position=@(2,0,0);$sceneDoc.nodes=$original+@($anchor,$prop); Write-Main
    $status=& "$PSScriptRoot/publish-bundle.ps1" @release -Version 2
    Expect ([bool]($status -match 'cooked=arena reused=alternate,cues,warm$')) 'Unexpected dependency invalidation'
    & "$PSScriptRoot/update-bundle.ps1" @client -SourceDir "$out/feed"
    & "$PSScriptRoot/update-bundle.ps1" @client -Offline
    $pack=[IO.File]::ReadAllBytes("$out/client/active.bepack")
    Expect ([Text.Encoding]::ASCII.GetString($pack,0,4) -ceq 'BEP3' -and [BitConverter]::ToInt32($pack,4) -eq 2) 'Expected version 2'
    $mesh=[byte[]]::new([BitConverter]::ToInt32($pack,8))
    [Buffer]::BlockCopy($pack,24,$mesh,0,$mesh.Length)
    Expect ([Convert]::ToHexString([SHA256]::HashData($mesh)) -ceq (Flat-Mesh 4)) 'Signed parent motion mismatch'
} finally { $key.Dispose() }
"PASS empty transforms: standalone, nested GLB and primitive, project BE4 movement and offline, $negative rejections, Web export=$WebExport; $out"
