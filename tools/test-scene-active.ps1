#requires -Version 7.5
using namespace System.Security.Cryptography
param([switch]$WebExport,[switch]$WebGPU)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=Split-Path $PSScriptRoot
$out=[IO.Directory]::CreateDirectory("$root/build/scene-active/$([guid]::NewGuid().ToString('N'))").FullName
$reader="$PSScriptRoot/read-scene.ps1"
$cook="$PSScriptRoot/cook-scene.ps1"
$player="$PSScriptRoot/player.ps1"
$scene="$out/main.scene"
$preview="$out/live.bemesh"
$nothing='Scene requires at least one renderable node'
$negative=0
function Save($rows,$file=$scene) {
    $doc=Get-Content "$root/assets/player.scene.json" -Raw | ConvertFrom-Json -AsHashtable
    $doc.nodes=$rows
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

# A standalone scene with no parent or model must also exclude disabled leaves.
$cube=@{id=4;name='Cube';mesh='cube';rgb='22BBAA';position=@(2,1,3);scale=@(1,1,1)}
$off=$cube.Clone(); $off.id=1; $off.active=$false; $off.actor=16; $off.layer=64
Save @($cube) "$out/cube.scene"
& $cook -Scene "$out/cube.scene" -OutFile "$out/cube.bemesh"
$expected=Digest "$out/cube.bemesh"
Save @($off,$cube)
& $cook -Scene $scene -Independent -Tint FFAA00 -OutFile $preview
Expect ((Digest $preview) -ceq $expected) 'Disabled root changed geometry'
Expect ((& $reader $scene -InspectActors) -ceq '[]') 'Disabled actor created a binding'
if ($WebExport) {
    & $player web -Scene $scene -OutDir "$out/standalone"
    Expect ((Digest "$out/standalone/base.bemesh") -ceq $expected) 'Standalone web root filter mismatch'
}
foreach ($value in $null,0,1,0.0,'false','true',@(),@{},@($true)) {
    $bad=$cube.Clone(); $bad.active=$value
    Save @($bad)
    Reject { & $reader $scene } 'Invalid active for node 4'
}
Save @((@{activeInHierarchy=$true}+$off))
Reject { & $reader $scene } 'Unknown field: activeInHierarchy'

# Inactive empty -> enabled primitive -> enabled GLB. Traversal must still
# compute world poses, enforce contracts and retain the GLB dependency.
Copy-Item "$root/assets/models/orbit.glb" "$out/orbit.glb"
$rig=@{id=1;name='Rig';mesh='empty';active=$false;actor=2;position=@(5,0,0);scale=@(1,1,1)}
$child=$cube.Clone(); $child.id=0; $child.actor=2; $child.parent=1
$model=@{id=3;name='Orbit';mesh='orbit.glb';rgb='55AA44';position=@(1,1,0);scale=@(1,1,1);actor=2;parent=0;active=$true}
Save @($rig,$child,$model,$cube)
$source=Digest $scene
$deps=@()
$local=& $reader $scene -Dependencies ([ref]$deps)
$world=& $reader $scene -WorldSpace
foreach ($rows in $local.nodes,$world.nodes) {
    Expect (($rows.active -join ',') -ceq 'False,True,True,True') 'Local state lost'
    Expect (($rows.activeInHierarchy -join ',') -ceq 'False,False,False,True') 'Invalid inherited state'
}
Expect ($local.nodes[2].parent -eq 0 -and $world.nodes[2].position[0] -eq 8) 'Disabled transform pruned too early'
Expect ($deps.Count -eq 1 -and (Digest $deps[0]) -ceq (Digest "$out/orbit.glb")) 'Lost hidden model dependency'
Expect ((& $reader $scene -InspectActors) -ceq '[]' -and (& $reader $scene -InspectModels) -ceq '[]') 'Hidden bindings exposed'
& "$PSScriptRoot/live-scene.ps1" -Scene $scene -Preview $preview -Once
Expect ((Digest $preview) -ceq $expected -and (Digest $scene) -ceq $source) 'Live did not match pruning or mutated source'
foreach ($case in @(
    @{field='parent';value=123;error='not an open ancestor'}
    @{field='rgb';value='00';error='Invalid node'}
    @{field='actor';value=3;error='actor mismatch'}
    @{field='layer';value=65;error='Invalid layer'}
    @{field='spin';value=$true;error='spinning'}
    @{field='position';value=@(10000,0,0);error='Invalid world transform'}
    @{field='mesh';value='../outside.glb';error='Invalid model path'}
    @{field='meshIndex';value=99;error='GLB import failed'}
)) {
    $bad=$model.Clone(); $bad[$case.field]=$case.value
    Save @($rig,$child,$bad,$cube)
    Reject { & $cook -Scene $scene -OutFile $preview } $case.error
}
Save @($rig,$child,$model,$cube)
[IO.File]::WriteAllBytes("$out/orbit.glb",[byte[]]::new(32))
Reject { & $cook -Scene $scene -OutFile $preview } 'GLB import failed'
Copy-Item "$root/assets/models/orbit.glb" "$out/orbit.glb" -Force
Save @($rig,$child,$model)
Expect ((& $reader $scene).nodes.Count -eq 3) 'Disabled document must be readable'
Reject { & $cook -Scene $scene -OutFile $preview } $nothing
Reject { & "$PSScriptRoot/live-scene.ps1" -Scene $scene -Preview $preview -Once } $nothing
Reject { & $player web -Scene $scene -OutDir "$out/standalone" } $nothing
Expect ((Digest $preview) -ceq $expected) 'Rejected edit replaced last good Live preview'
if ($WebExport) { Expect ((Digest "$out/standalone/base.bemesh") -ceq $expected) 'Rejected build changed web output' }

$rig.active=$true
Save @($rig,$child,$model)
$actors=& $reader $scene -InspectActors | ConvertFrom-Json
$models=& $reader $scene -InspectModels | ConvertFrom-Json
Expect (($actors.id -join ',') -ceq '0,3' -and $models.id -eq 3) 'Reactivation did not recover bindings'
& "$PSScriptRoot/live-scene.ps1" -Scene $scene -Preview $preview -Once
$flatChild=$child.Clone(); $flatChild.Remove('parent'); $flatChild.position=@(7,1,3)
$flatModel=$model.Clone(); $flatModel.Remove('parent'); $flatModel.position=@(8,2,3)
Save @($flatChild,$flatModel) "$out/flat.scene"
& $cook -Scene "$out/flat.scene" -OutFile "$out/flat.bemesh"
Expect ((Digest $preview) -ceq (Digest "$out/flat.bemesh")) 'Reactivated mixed mesh pose mismatch'
$child.active=$false
Save @($rig,$child,$model,(@{parent=1;actor=2}+$cube))
$rows=(& $reader $scene).nodes
Expect (($rows.activeInHierarchy -join ',') -ceq 'True,False,False,True') 'Child flag leaked to sibling'

# Toggle just one local flag in the real main.scene. The signed mesh payloads
# must equal independently pruned/flattened versions, including offline replay.
$project="$out/Active QA"
$null=& "$PSScriptRoot/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $project
$plan=& "$PSScriptRoot/project-graph.ps1" -Project $project
$main=$plan.MainScene
$doc=Get-Content $main -Raw | ConvertFrom-Json -AsHashtable
$original=$doc.nodes
$group=@{id=100;name='Group';mesh='empty';active=$false;position=@(0,0,0);scale=@(1,1,1)}
$prop=$cube.Clone(); $prop.id=101
function Write-Main($rows) {
    $doc.nodes=$rows
    $doc | ConvertTo-Json -Depth 8 -Compress | Set-Content -LiteralPath $main -Encoding utf8NoBOM
}
& $cook -Scene $main -OutFile "$out/before.bemesh"
& $cook -Scene $main -Tint $plan.MainTint -OutFile "$out/tinted.bemesh"
Write-Main ($original+@($prop))
& $cook -Scene $main -OutFile "$out/after.bemesh"
$prop.parent=100
Write-Main ($original+@($group,$prop))
if ($WebExport) {
    & $player web -Project $project -AssetGroup main -OutDir "$out/web"
    Expect ((Digest "$out/web/base.bemesh") -ceq (Digest "$out/tinted.bemesh")) 'Project main mismatch'
}
function Check-Pack([int]$version,[string]$file) {
    $pack=[IO.File]::ReadAllBytes("$out/client/active.bepack")
    Expect ([Text.Encoding]::ASCII.GetString($pack,0,4) -ceq 'BEP3' -and [BitConverter]::ToInt32($pack,4) -eq $version) 'Wrong pack version'
    $mesh=[byte[]]::new([BitConverter]::ToInt32($pack,8))
    [Buffer]::BlockCopy($pack,24,$mesh,0,$mesh.Length)
    Expect ([Convert]::ToHexString([SHA256]::HashData($mesh)) -ceq (Digest $file)) 'Signed activation mismatch'
}
$key=[ECDsa]::Create([ECCurve+NamedCurves]::nistP256)
try {
    $release=@{Signer=$key;Project=$project;CookCache="$out/cache";OutDir="$out/feed"}
    $client=@{ApplicationId=(& "$PSScriptRoot/player-identity.ps1" -Project $project).applicationId;Cache="$out/client";PublicKey="$out/public.der"}
    [IO.File]::WriteAllBytes($client.PublicKey,$key.ExportSubjectPublicKeyInfo())
    & "$PSScriptRoot/publish-bundle.ps1" @release -Version 1
    & "$PSScriptRoot/update-bundle.ps1" @client -SourceDir "$out/feed"
    Check-Pack 1 "$out/before.bemesh"
    $manifest=Digest "$out/feed/bundle.txt"
    Write-Main @($group,$prop)
    Reject { & "$PSScriptRoot/publish-bundle.ps1" @release -Version 2 } $nothing
    Expect ((Digest "$out/feed/bundle.txt") -ceq $manifest) 'Disabled scene replaced release'
    $group.active=$true
    Write-Main ($original+@($group,$prop))
    $status=& "$PSScriptRoot/publish-bundle.ps1" @release -Version 2
    Expect ([bool]($status -match 'cooked=arena reused=alternate,cues,warm$')) 'Unexpected activation invalidation'
    & "$PSScriptRoot/update-bundle.ps1" @client -SourceDir "$out/feed"
    & "$PSScriptRoot/update-bundle.ps1" @client -Offline
    Check-Pack 2 "$out/after.bemesh"
} finally { $key.Dispose() }

if ($WebGPU) {
    # Reference meshes are flat, without any activation metadata. Only the
    # packaged game uses parenting and inherited deactivation.
    $keep=@{id=904;name='Keep';mesh='cube';rgb='40DBC4';position=@(-1,0.5,0);scale=@(0.5,0.5,0.5)}
    $tip=@{id=902;name='Tip';mesh='cube';rgb='FF9C63';position=@(2,2,0);scale=@(0.5,0.5,0.5)}
    Write-Main (@($keep)+$original)
    & $cook -Scene $main -Tint $plan.MainTint -OutFile "$out/world.bemesh"
    Write-Main (@($tip,$keep)+$original)
    & $cook -Scene $main -Tint $plan.MainTint -OutFile "$out/on.bemesh"
    $group.position=@(1,0,0); $group.active=$false
    $tip.parent=$group.id; $tip.position=@(1,2,0)
    Write-Main (@($group,$tip,$keep)+$original)
    & $player web -Project $project -AssetGroup main -OutDir "$out/players/web"
    & node "$root/web/verify-scene-active.mjs" $out
    if ($LASTEXITCODE) { throw 'WebGPU activation gate failed' }
}
"PASS scene active: local, inherited, disabled GLB, Live, signed BE4 and offline, $negative rejections, Web export=$WebExport, WebGPU=$WebGPU; $out"
