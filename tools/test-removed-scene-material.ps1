#requires -Version 7.5
# No window or project scripts. Exercise the production reader, primitive cooker
# and mesh importer with our own disposable authoring inputs.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path $PSScriptRoot
$out = [IO.Directory]::CreateDirectory("$root/build/removed-material/$([guid]::NewGuid().ToString('N'))").FullName
$scene = "$out/main.scene"
$mesh = "$out/live.bemesh"
$reader = "$PSScriptRoot/read-scene.ps1"
$cook = "$PSScriptRoot/cook-scene.ps1"
$doc = Get-Content -LiteralPath "$root/assets/player.scene.json" -Raw | ConvertFrom-Json -AsHashtable
$negative = 0
function Save([array]$nodes) {
    $doc.nodes = $nodes
    $doc | ConvertTo-Json -Depth 8 -Compress | Set-Content -LiteralPath $scene -Encoding utf8NoBOM
}
function Expect([bool]$ok, [string]$reason) { if (!$ok) { throw $reason } }
function Digest($path) { (Get-FileHash -LiteralPath $path).Hash }
function Emit([array]$nodes) {
    Save $nodes
    $before = Digest $scene
    $null = & $cook -Scene $scene -OutFile $mesh -Independent -Tint 'E12749'
    Expect ((Digest $scene) -ceq $before) 'Cook rewrote authored material fields'
    return Digest $mesh
}
function Check-Vertices([int]$rgb, [int]$binding) {
    $bytes = [IO.File]::ReadAllBytes($mesh)
    # No behavior prefix on these fixtures: 21 words then 11 words per vertex.
    Expect ($bytes.Length -gt 84 -and ($bytes.Length-84)%132 -eq 0) 'Invalid BE2 geometry'
    for ($i=84; $i -lt $bytes.Length; $i+=44) {
        if ([BitConverter]::ToSingle($bytes,$i+24) -ne $rgb -or
            [BitConverter]::ToSingle($bytes,$i+40) -ne $binding) {
            throw "Unexpected vertex color or material code at byte $i"
        }
    }
}
function Reject($node,[string]$expected) {
    Save @($node)
    try { $null = & $cook -Scene $scene -OutFile $mesh }
    catch {
        if ($_.Exception.Message -notmatch $expected) { throw }
        Expect ((Digest $mesh) -ceq $script:lastGood) 'Invalid input replaced last good output'
        $script:negative++
        return
    }
    throw "Expected rejection: $expected"
}

$base = @{id=1;name='Mesh';mesh='cube';position=@(1,0,0);scale=@(1,1,1)}
$explicit = @{rgb='FFFFFF';layer=0;spin=$false;tint=$false}
$removed = @{material=$false}
$legacy = Emit @($base + @{rgb='123456'})
Check-Vertices 0xE12749 1
$cube = Emit @($base + $removed)
Check-Vertices 0xFFFFFF 0
Expect ($cube -cne $legacy -and $cube -ceq (Emit @($base + $explicit))) 'ID 1 did not emit neutral cube'
$other = $base.Clone(); $other.id=4; $other.mesh='pyramid'
$null = Emit @($other + @{rgb='123456'})
Check-Vertices 0x123456 0
$flat = $other.Clone(); $flat.position=@(2,0,0)
$child = $other + @{parent=1}
$tree = Emit @(($base + $removed),($child + $removed))
Expect ($tree -ceq (Emit @(($base + $explicit),($flat + $explicit)))) 'Material removal changed hierarchy transforms'

Copy-Item -LiteralPath "$root/assets/models/orbit.glb" -Destination "$out/orbit.glb"
$model = $base.Clone(); $model.mesh='orbit.glb'; $model.meshIndex=0; $model.actor=7
$glb = Emit @($model + $removed)
Check-Vertices 0xFFFFFF (7*1024+256)
Expect ($glb -ceq (Emit @($model + $explicit))) 'GLB actor or neutral material mismatch'
$lastGood = Digest $mesh
Reject $base 'Invalid node 1'
foreach ($value in $true,$null,0,1,'false',@{},@()) {
    Reject ($base + @{material=$value}) 'Expected material:false'
}
foreach ($key in $explicit.Keys) {
    foreach ($value in $explicit[$key],$null) {
        $bad = $base + $removed; $bad[$key]=$value
        Reject $bad "material:false cannot specify $key"
    }
}
$empty = $base.Clone(); $empty.mesh='empty'
foreach ($value in $false,$true,$null) {
    Reject ($empty + @{material=$value}) 'Empty node 1 cannot specify material'
}
$inactive = $base + $removed + @{active=$false;spin=$false}
Reject $inactive 'material:false cannot specify spin'
[ordered]@{cube=$cube;glb=$glb;hierarchy=$tree;rejected=$negative;output=$out} | ConvertTo-Json -Compress
