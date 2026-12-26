#requires -Version 7.5
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
$be = "$PSScriptRoot/be.ps1"
$rejections = 0
function Write-Utf8([string]$Path, [string]$Text) {
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Path))
    [IO.File]::WriteAllText($Path, $Text, [Text.UTF8Encoding]::new($false))
}
function Invoke-Be([string[]]$Arguments) {
    $raw = @(& $be @Arguments)
    if ($raw.Count -ne 1) { throw "Expected one JSON line, got $($raw.Count): $($raw -join ' | ')" }
    return ($raw[0] | ConvertFrom-Json -DateKind String)
}
function Assert-True([bool]$Condition, [string]$Message) { if (!$Condition) { throw $Message } }
function Assert-Fails([scriptblock]$Case, [string]$Pattern) {
    try { $null = & $Case } catch {
        if ($_.Exception.Message -notmatch $Pattern) { throw "Wrong rejection: $($_.Exception.Message)" }
        $script:rejections++
        return
    }
    throw "Accepted invalid text asset: $Pattern"
}
$run = New-BeRunCache
try {
    $p = $run.FullName
    Write-Utf8 "$p/blackengine.project.json" '{"format":"blackengine.project/1","name":"text-asset-test"}'
    $obj = "mtllib quad.mtl`nv 0 0 0`nv 2 0 0`nv 2 1 0`nv 0 1 0`nvt 0 0`nvt 1 0`nvt 1 1`nvt 0 1`nvn 0 0 1`nusemtl Wall`nf 1/1/1 2/2/1 3/3/1 4/4/1`nusemtl Ghost`n"
    $mtl = "newmtl Wall`nKa 0.1 0.1 0.1`nKd 0.8 0.2 0.2`nKs 0.3 0.3 0.3`nNs 96`nd 0.95`nillum 2`nnewmtl Floor`nKd 0.5`n"
    Write-Utf8 "$p/assets/models/quad.obj" $obj
    Write-Utf8 "$p/assets/models/quad.mtl" $mtl
    $missingMtlObj = "mtllib gone.mtl`nv 0 0 0`nv 1 0 0`nv 0 1 0`nusemtl Wall`nf 1 2 3`n"
    Write-Utf8 "$p/assets/models/missing-mtl.obj" $missingMtlObj
    $map = '{"width":2,"height":2,"tilewidth":16,"tileheight":16,"orientation":"orthogonal","infinite":false,"layers":[{"type":"tilelayer","name":"ground","width":2,"height":2,"data":[1,2,0,3]},{"type":"objectgroup","name":"spawn","objects":[{"id":7,"name":"player","type":"spawn","x":32,"y":48.5,"width":16,"height":16},{"id":8,"name":"marker","class":"waypoint","x":1,"y":2,"point":true}]}]}'
    Write-Utf8 "$p/assets/maps/level.json" $map

    $o = Invoke-Be @('asset', 'obj', $p, 'assets/models/quad.obj')
    Assert-True ($o.format -ceq 'blackengine.obj/1' -and $o.action -ceq 'inspect' -and $o.asset -ceq 'assets/models/quad.obj' -and
        $o.container -ceq 'obj' -and $o.vertices -eq 4 -and $o.texCoords -eq 4 -and $o.normals -eq 1 -and $o.faces -eq 1 -and $o.triangles -eq 2 -and
        $o.materials -eq 2 -and $o.mtlFiles.Count -eq 1 -and $o.mtlFiles[0] -ceq 'quad.mtl' -and $o.mtlMaterials -eq 2 -and
        $o.missingMtlFiles.Count -eq 0 -and $o.undefinedMaterials.Count -eq 1 -and $o.undefinedMaterials[0] -ceq 'Ghost' -and
        $o.materialData.Count -eq 2 -and $o.materialData[0].name -ceq 'Wall' -and $o.materialData[0].kd[0] -eq 0.8 -and
        $o.materialData[0].ns -eq 96 -and $o.materialData[0].d -eq 0.95 -and $o.materialData[0].illum -eq 2 -and
        $o.minX -eq 0 -and $o.minY -eq 0 -and $o.minZ -eq 0 -and $o.maxX -eq 2 -and $o.maxY -eq 1 -and $o.maxZ -eq 0 -and
        $o.bytes -eq (Get-Item -LiteralPath "$p/assets/models/quad.obj").Length -and
        $o.sha256 -ceq (Get-FileHash -LiteralPath "$p/assets/models/quad.obj" -Algorithm SHA256).Hash.ToLowerInvariant() -and
        $o.guid -cmatch '\A[0-9a-f]{12}4[0-9a-f]{3}[89ab][0-9a-f]{15}\z') "Wrong OBJ inspect result: $($o | ConvertTo-Json -Compress)"
    Assert-True (Test-Path -LiteralPath "$p/assets/models/quad.obj.meta" -PathType Leaf) 'OBJ .meta missing'
    $mo = Invoke-Be @('asset', 'obj', $p, 'assets/models/missing-mtl.obj')
    Assert-True ($mo.mtlFiles.Count -eq 1 -and $mo.mtlFiles[0] -ceq 'gone.mtl' -and $mo.mtlMaterials -eq 0 -and
        $mo.missingMtlFiles.Count -eq 1 -and $mo.missingMtlFiles[0] -ceq 'gone.mtl' -and
        $mo.undefinedMaterials.Count -eq 1 -and $mo.undefinedMaterials[0] -ceq 'Wall') "Wrong missing MTL result: $($mo | ConvertTo-Json -Compress)"

    $t = Invoke-Be @('asset', 'tiled', $p, 'assets/maps/level.json')
    Assert-True ($t.format -ceq 'blackengine.tiled/1' -and $t.action -ceq 'inspect' -and $t.asset -ceq 'assets/maps/level.json' -and
        $t.container -ceq 'tiled' -and $t.width -eq 2 -and $t.height -eq 2 -and $t.tileWidth -eq 16 -and $t.tileHeight -eq 16 -and
        $t.orientation -ceq 'orthogonal' -and $t.infinite -eq $false -and $t.tileLayers -eq 1 -and $t.objectLayers -eq 1 -and
        $t.tiles -eq 4 -and $t.usedTiles -eq 3 -and $t.objects -eq 2 -and
        $t.sha256 -ceq (Get-FileHash -LiteralPath "$p/assets/maps/level.json" -Algorithm SHA256).Hash.ToLowerInvariant() -and
        $t.guid -cmatch '\A[0-9a-f]{12}4[0-9a-f]{3}[89ab][0-9a-f]{15}\z') "Wrong Tiled inspect result: $($t | ConvertTo-Json -Compress)"
    Assert-True (Test-Path -LiteralPath "$p/assets/maps/level.json.meta" -PathType Leaf) 'Tiled .meta missing'

    $verify = Invoke-Be @('asset', 'verify', $p)
    Assert-True ($verify.assets -eq 4 -and $verify.guids -eq 4) "Verify counts wrong: $($verify | ConvertTo-Json -Compress)"
    Write-Utf8 "$p/assets/maps/level.tmj" $map
    $tmj = Invoke-Be @('asset', 'tiled', $p, 'assets/maps/level.tmj')
    Assert-True ($tmj.usedTiles -eq $t.usedTiles -and $tmj.sha256 -ceq $t.sha256 -and $tmj.guid -cne $t.guid) 'TMJ inspection or asset identity failed'
    $o2 = Invoke-Be @('asset', 'obj', $p, 'assets/models/quad.obj')
    Assert-True ($o2.guid -ceq $o.guid -and $o2.sha256 -ceq $o.sha256) 'Repeat OBJ inspect changed identity or digest'

    Assert-Fails { Invoke-Be @('asset', 'obj', $p, 'assets/maps/level.json') } 'Expected a \.obj asset'
    Assert-Fails { Invoke-Be @('asset', 'tiled', $p, 'assets/models/quad.obj') } 'Expected a \.json asset'
    Assert-Fails { Invoke-Be @('asset', 'obj', $p, 'assets/../quad.obj') } 'Invalid asset path'
    Assert-Fails { Invoke-Be @('asset', 'tiled', $p, 'assets/maps~/level.json') } 'Invalid asset path'
    Assert-Fails { Invoke-Be @('asset', 'obj', $p, 'assets/models/quad.obj~') } 'Invalid asset path'
    Assert-Fails { Invoke-Be @('asset', 'tiled', $p, 'assets/maps/level.json~') } 'Invalid asset path'
    Assert-Fails { Invoke-Be @('asset', 'obj', $p, 'assets/models/missing.obj') } 'not found'
    Assert-Fails { Invoke-Be @('asset', 'tiled', $p, 'assets/maps/missing.json') } 'not found'
    Write-Utf8 "$p/assets/models/bad.obj" "# no vertices`n"
    Assert-Fails { Invoke-Be @('asset', 'obj', $p, 'assets/models/bad.obj') } 'Invalid OBJ|failed|exit'
    Assert-True (!(Test-Path -LiteralPath "$p/assets/models/bad.obj.meta")) 'Rejected OBJ created a .meta sidecar'
    Write-Utf8 "$p/assets/models/unsafe-mtl.obj" "mtllib ../evil.mtl`nv 0 0 0`nv 1 0 0`nv 0 1 0`nf 1 2 3`n"
    Assert-Fails { Invoke-Be @('asset', 'obj', $p, 'assets/models/unsafe-mtl.obj') } 'Invalid OBJ mtllib|failed|exit'
    Assert-True (!(Test-Path -LiteralPath "$p/assets/models/unsafe-mtl.obj.meta")) 'Unsafe mtllib OBJ created a .meta sidecar'
    Write-Utf8 "$p/assets/maps/bad.json" '{"layers":[]}'
    Assert-Fails { Invoke-Be @('asset', 'tiled', $p, 'assets/maps/bad.json') } 'Invalid Tiled map|failed|exit'
    Assert-True (!(Test-Path -LiteralPath "$p/assets/maps/bad.json.meta")) 'Rejected Tiled map created a .meta sidecar'
    Write-Utf8 "$p/assets/maps/broken.json" '{bad json'
    Assert-Fails { Invoke-Be @('asset', 'tiled', $p, 'assets/maps/broken.json') } 'invalid json|failed|exit'
    Assert-True (!(Test-Path -LiteralPath "$p/assets/maps/broken.json.meta")) 'Broken Tiled map created a .meta sidecar'

    [ordered]@{ format = 'blackengine.text-asset-test/1'; ok = $true; objTriangles = $o.triangles; tiledUsed = $t.usedTiles; rejections = $rejections } | ConvertTo-Json -Compress
} finally { Close-BeRunCache $run }
