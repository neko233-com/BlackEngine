# Shared OBJ/Tiled fixtures and assertions for cross-platform suites.
function New-TextInspectFixtures([string]$Root) {
    $dir = Join-Path $Root 'build/cross-text-fixture'
    if (Test-Path -LiteralPath $dir) {
        $item = Get-Item -LiteralPath $dir -Force
        if (!($item.Attributes -band [IO.FileAttributes]::Directory) -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Invalid text fixture dir: $dir" }
        Remove-Item -LiteralPath $dir -Recurse -Force
    }
    [void][IO.Directory]::CreateDirectory($dir)
    $utf8 = [Text.UTF8Encoding]::new($false)
    [IO.File]::WriteAllText((Join-Path $dir 'quad.obj'),
        "v 0 0 0`nv 2 0 0`nv 2 1 0`nv 0 1 0`nvt 0 0`nvt 1 0`nvt 1 1`nvt 0 1`nvn 0 0 1`nf 1/1/1 2/2/1 3/3/1 4/4/1`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $dir 'bad.obj'), "# no vertices`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $dir 'level.json'),
        '{"width":2,"height":2,"tilewidth":16,"tileheight":16,"orientation":"orthogonal","infinite":false,"layers":[{"type":"tilelayer","name":"ground","width":2,"height":2,"data":[1,2,0,3]},{"type":"objectgroup","name":"spawn","objects":[{"id":7,"name":"player","type":"spawn","x":32,"y":48.5,"width":16,"height":16},{"id":8,"name":"marker","class":"waypoint","x":1,"y":2,"point":true}]}]}', $utf8)
    [IO.File]::WriteAllText((Join-Path $dir 'bad.json'), '{"layers":[]}', $utf8)
    return @{
        Obj = 'build/cross-text-fixture/quad.obj'; BadObj = 'build/cross-text-fixture/bad.obj'
        Tiled = 'build/cross-text-fixture/level.json'; BadTiled = 'build/cross-text-fixture/bad.json'
    }
}
function Get-SingleJson([string]$Output, [string]$Format) {
    $line = @($Output -split "`r?`n" | Where-Object { $_.Trim().StartsWith('{') } | Select-Object -Last 1)
    if ($line.Count -ne 1) { throw "Missing $Format summary: $Output" }
    $o = $line[0].Trim() | ConvertFrom-Json -DateKind String
    if ($o.format -cne $Format -or !$o.ok) { throw "Wrong $Format summary: $($line[0])" }
    return $o
}
function Assert-ObjInspectSummary([string]$Output) {
    $o = Get-SingleJson $Output 'blackengine.obj-inspect/1'
    if ($o.container -cne 'obj' -or $o.vertices -ne 4 -or $o.texCoords -ne 4 -or $o.normals -ne 1 -or
        $o.faces -ne 1 -or $o.triangles -ne 2 -or $o.minX -ne 0 -or $o.maxX -ne 2 -or $o.maxY -ne 1 -or $o.maxZ -ne 0) {
        throw "Wrong OBJ summary: $Output"
    }
}
function Assert-TiledInspectSummary([string]$Output) {
    $o = Get-SingleJson $Output 'blackengine.tiled-inspect/1'
    if ($o.container -cne 'tiled' -or $o.width -ne 2 -or $o.height -ne 2 -or $o.tileWidth -ne 16 -or $o.tileHeight -ne 16 -or
        $o.orientation -cne 'orthogonal' -or $o.infinite -ne $false -or $o.tileLayers -ne 1 -or $o.objectLayers -ne 1 -or
        $o.tiles -ne 4 -or $o.usedTiles -ne 3 -or $o.objects -ne 2) {
        throw "Wrong Tiled summary: $Output"
    }
}
