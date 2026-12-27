#requires -Version 7.5
param([switch]$WebExport)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path $PSScriptRoot
$out = [IO.Directory]::CreateDirectory("$root/build/scene-parents/$([guid]::NewGuid().ToString('N'))").FullName
$scene = "$out/main.scene"
$reader = "$PSScriptRoot/read-scene.ps1"
$cook = "$PSScriptRoot/cook-scene.ps1"
Copy-Item -LiteralPath "$root/assets/models/orbit.glb" -Destination "$out/orbit.glb"
function Save($rows, $file=$scene) {
    $doc = Get-Content -LiteralPath "$root/assets/player.scene.json" -Raw | ConvertFrom-Json -AsHashtable
    $doc.nodes = $rows
    $doc | ConvertTo-Json -Depth 8 -Compress | Set-Content -LiteralPath $file -Encoding utf8NoBOM
}
function Digest($path) { (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash }
function Expect([bool]$ok,[string]$reason) { if (!$ok) { throw $reason } }
function Row([long]$id) {
    @{id=$id;name="node$id";mesh='cube';rgb='FFA030';position=@(0,0,0);scale=@(1,1,1)}
}
function Check-SignedUpdate($rows,$flatRows) {
    # Local, ephemeral signing only. Moving the root must change all child
    # pivots (including GLB) without invalidating the texture cache.
    $graph = "$out/game.graph.json"
    Copy-Item -LiteralPath "$root/assets/player.texture.json" -Destination "$out/tile.json"
    @{
        format='blackengine.graph/1'; default='main'
        assets=@{rig=@{scene='main.scene'};tile=@{texture='tile.json'};tone=@{rgb='8800FF'}}
        packages=@{main=@('rig','tile','tone')}
    } | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $graph -Encoding utf8NoBOM
    $key = [Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
    try {
        $release = @{Graph=$graph;CookCache="$out/cache";Signer=$key;OutDir="$out/feed"}
        $client = @{Cache="$out/client";PublicKey="$out/public.der"}
        [IO.File]::WriteAllBytes($client.PublicKey,$key.ExportSubjectPublicKeyInfo())
        & "$PSScriptRoot/publish-bundle.ps1" @release -Version 1
        & "$PSScriptRoot/update-bundle.ps1" @client -SourceDir "$out/feed"
        $published = Digest "$out/feed/bundle.txt"
        $rows[1].parent=3
        Save $rows
        $rejected=$false
        try { & "$PSScriptRoot/publish-bundle.ps1" @release -Version 2 }
        catch { if ($_.Exception.Message -notmatch 'not an open ancestor') { throw }; $rejected=$true }
        Expect ($rejected -and (Digest "$out/feed/bundle.txt") -ceq $published) 'Broken hierarchy replaced signed manifest'
        $rows[1].parent=0
        $rows[0].position[0]+=5
        Save $rows
        $status = & "$PSScriptRoot/publish-bundle.ps1" @release -Version 2
        Expect ([bool]($status -match '^BPK2 cooked=rig reused=tile$')) 'Parent motion should only recook the scene'
        & "$PSScriptRoot/update-bundle.ps1" @client -SourceDir "$out/feed"
        & "$PSScriptRoot/update-bundle.ps1" @client -Offline
        $active = [IO.File]::ReadAllBytes("$out/client/active.bepack")
        Expect ([BitConverter]::ToInt32($active,4) -eq 2) 'Stale version after offline recovery'
        $mesh = [byte[]]::new([BitConverter]::ToInt32($active,8))
        [Buffer]::BlockCopy($active,24,$mesh,0,$mesh.Length)
        $flatRows[0].position=@(15,4,20)
        foreach ($i in 1..3) { $flatRows[$i].position[0]+=5 }
        Save $flatRows "$out/moved.scene"
        & $cook -Scene "$out/moved.scene" -OutFile "$out/moved.bemesh"
        $digest = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($mesh))
        Expect ($digest -ceq (Digest "$out/moved.bemesh")) 'Active BE4 mesh differs from manually moved children'
    } finally { $key.Dispose() }
}
# Both corners of the hierarchy cross the primitive/model split in the mixed case.
# A quarter-turn sends +X to -Z, +Z to +X. The second turn cancels the first.
foreach ($type in 'cube','orbit.glb') {
    $quarter = [Math]::PI / 2
    $nodes = @(
        @{id=0;name='rig';mesh='plane';rgb='446677';position=@(10,4,20);scale=@(2,3,2);yaw=$quarter;actor=7}
        @{id=1;name='body';mesh=$type;rgb='AA3322';position=@(1,2,3);scale=@(0.5,2,0.5);yaw=-$quarter;spin=$false;actor=7;parent=0}
        @{id=3;name='tip';mesh='pyramid';rgb='1144AA';position=@(-2,1,1);scale=@(4,0.5,2);yaw=0.3;actor=7;parent=1}
        @{id=2;name='mirror';mesh='cube';rgb='336699';position=@(1,0,-1);scale=@(1,1,1);actor=7;parent=0}
        @{id=4;name='root';mesh='cube';rgb='112233';position=@(2,1,3);scale=@(5,3,6);parent=$null}
    )
    Save $nodes
    $before = Digest $scene
    $flat = @($nodes | ForEach-Object { $r=$_.Clone(); $r.Remove('parent'); $r })
    $flat[1].position=@(16,10,18); $flat[1].scale=@(1,6,1); $flat[1].yaw=0
    $flat[2].position=@(14,16,19); $flat[2].scale=@(4,3,2)
    $flat[3].position=@(8,4,18); $flat[3].scale=@(2,3,2); $flat[3].yaw=$quarter
    Save $flat "$out/flat.scene"
    $local = & $reader $scene
    $world = & $reader $scene -WorldSpace
    Expect ($local.nodes[1].parent -eq 0 -and ($local.nodes[2].position -join ',') -ceq '-2,1,1') 'Default read must keep locals'
    foreach ($i in 0..4) {
        Expect (!$world.nodes[$i].Contains('parent')) 'Flattened row retained a parent'
        foreach ($key in 'position','scale','yaw') {
            $a=@($world.nodes[$i][$key]); $b=@($flat[$i][$key])
            Expect ($a.Count -eq $b.Count) "Invalid $key count"
            for ($j=0; $j -lt $a.Count; $j++) {
                Expect ([Math]::Abs([double]$a[$j] - [double]$b[$j]) -lt 1e-10) "Wrong world $key at $i/$j"
            }
        }
    }
    $actual = "$out/$type.bemesh"
    $expected = "$out/$type-flat.bemesh"
    & $cook -Scene $scene -OutFile $actual -Tint 8800FF
    & $cook -Scene "$out/flat.scene" -OutFile $expected -Tint 8800FF
    Expect ((Digest $actual) -ceq (Digest $expected)) "Flattening changed BE2: $type"
    & "$PSScriptRoot/update-player.ps1" -Scene -ValidatePayload ([IO.File]::ReadAllBytes($actual))
    & "$PSScriptRoot/live-scene.ps1" -Scene $scene -Preview "$out/live.bemesh" -Once
    & $cook -Scene "$out/flat.scene" -OutFile "$out/base.bemesh"
    Expect ((Digest "$out/live.bemesh") -ceq (Digest "$out/base.bemesh")) "Live cook differs: $type"
    if ($WebExport -and $type -eq 'cube') {
        & "$PSScriptRoot/player.ps1" web -Scene $scene -Texture "$root/assets/player.texture.json" -OutDir "$out/web"
        Expect ((Digest "$out/web/base.bemesh") -ceq (Digest "$out/base.bemesh")) 'Standalone primitive build bypassed parent transforms'
    }
    Expect ((Digest $scene) -ceq $before) 'Source modified during cooking'
    if ($type -eq 'orbit.glb') { Check-SignedUpdate $nodes $flat }
}

# A quarter-turn on X followed by Z maps (x,y,z) to (z,x,y).
# Check both cookers, including the inverse-scaled vertex normals.
$tilted=@((Row 0),(Row 2))
$tilted[1].mesh='orbit.glb'
Save $tilted "$out/axes.scene"
& $cook -Scene "$out/axes.scene" -OutFile "$out/straight.bemesh"
foreach($row in $tilted){$row.pitch=$quarter;$row.roll=$quarter}
Save $tilted "$out/axes.scene"
& $cook -Scene "$out/axes.scene" -OutFile "$out/tilted.bemesh"
$a=[IO.File]::ReadAllBytes("$out/straight.bemesh")
$b=[IO.File]::ReadAllBytes("$out/tilted.bemesh")
Expect ($a.Length -eq $b.Length -and $a.Length -gt 84+36*44) 'Missing cooked axes or GLB data'
for($i=84;$i -lt $a.Length;$i+=44){
    foreach($offset in 0,12){
        for($j=0;$j -lt 3;$j++){
            $expected=[BitConverter]::ToSingle($a,$i+$offset+4*(($j+2)%3))
            $actual=[BitConverter]::ToSingle($b,$i+$offset+4*$j)
            if([Math]::Abs($expected-$actual) -gt 0.00001){throw "Wrong X/Z rotation at $i / $offset / $j"}
        }
    }
}
$tilted[1].parent=0;$tilted[1].position=@(1,2,3)
Save $tilted "$out/axes.scene"
$child=(& $reader "$out/axes.scene" -WorldSpace).nodes[1]
Expect ([Math]::Abs($child.position[0]-3) -lt 1e-8 -and [Math]::Abs($child.position[1]-1) -lt 1e-8 -and
    [Math]::Abs($child.position[2]-2) -lt 1e-8) 'Parent pitch/roll did not transform child position'
$lastGood = Digest "$out/live.bemesh"
$negative = 0
function Reject($rows,[string]$reason) {
    Save $rows "$out/invalid.scene"
    try { $null = & $cook -Scene "$out/invalid.scene" -OutFile "$out/live.bemesh" }
    catch {
        if ($_.Exception.Message -notmatch $reason) { throw }
        $script:negative++
        return
    }
    throw "Expected rejection: $reason"
}
$p = Row 0; $q = Row 2; $r = Row 3; $r.parent=2
$tilted[0].scale=@(2,3,2)
Reject $tilted 'uniform parent scale'
Reject @(@{pitch='90'} + (Row 7)) 'Expected number'
Reject @(@{roll=10001} + (Row 7)) 'Expected number'
foreach ($bad in '0',0.5,-1,$false,@(0),@{id=0}) {
    $q.parent=$bad
    Reject @($p,$q) 'Invalid parent'
}
foreach ($bad in 2,3,99) {
    $q.parent=$bad
    Reject @($p,$q,$r) 'not an open ancestor'
}
$q.parent=0
Reject @($p,(Row 4),$q) 'not an open ancestor'
Reject @($p,$q,(@{parent=0} + (Row 4)),$r) 'not an open ancestor'
$p.parent=2
Reject @($p,$q) 'not an open ancestor'
$p.Remove('parent')
Reject @((Row 1),(@{parent=1} + (Row 2))) 'spinning'
Reject @($p,(@{parent=0} + (Row 1))) 'spinning'
Reject @($p,(@{actor=2} + $q)) 'actor mismatch'
$p.scale=@(1,1,1.00000001)
Reject @($p,$q) 'equal X and Z'
$p.scale=@(2,1,2); $q.position=@(5001,0,0)
Reject @($p,$q) 'world transform'
$q.position=@(0,0,0); $q.scale=@(5001,1,1)
Reject @($p,$q) 'world transform'
$p.scale=@(0.5,1,0.5); $q.scale=@(0.0001,1,1)
Reject @($p,$q) 'world transform'
$p.yaw=10000; $q.yaw=1; $q.scale=@(1,1,1)
Reject @($p,$q) 'world transform'
$chain = @(foreach ($i in 0..33) {
    $n = Row ([long]::MaxValue - $i)
    if ($i) { $n.parent=[long]::MaxValue - ($i-1) }
    $n
})
Save $chain[0..32] "$out/deep.scene"
$deep = & $reader "$out/deep.scene" -WorldSpace
Expect ($deep.nodes.Count -eq 33 -and $deep.nodes[32].id -eq ([long]::MaxValue-32)) 'Depth 32 or full-width IDs rejected'
Reject $chain 'depth exceeds 32'
Expect ((Digest "$out/live.bemesh") -ceq $lastGood) 'Invalid edit clobbered the previous mesh'
"PASS scene parents: 2 BE2 pairs, 2 live cooks, signed BE4 move/reject/offline, $negative cook rejections, depth 32, Web export=$WebExport; $out"
