# Shared glTF inspector fixtures + assertions for native/cross-platform suites.
function Write-Utf8([string]$Path, [string]$Text) {
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Path))
    [IO.File]::WriteAllText($Path, $Text, [Text.UTF8Encoding]::new($false))
}
function Reset-FixtureDir([string]$Path) {
    if (Test-Path -LiteralPath $Path) {
        $item = Get-Item -LiteralPath $Path
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Refusing linked fixture directory: $Path" }
        Remove-Item -LiteralPath $Path -Recurse -Force
    }
    [void][IO.Directory]::CreateDirectory($Path)
}
function New-GltfInspectFixtures([string]$Root) {
    $base = Join-Path $Root 'build/cross-gltf-inspect'
    Reset-FixtureDir $base
    $binHex = '0000000000000000000000000000803f0000000000000000000000000000803f00000000000001000200'
    $bin = [Convert]::FromHexString($binHex)
    if ($bin.Length -ne 42) { throw 'Bad glTF fixture buffer length' }
    $jsonGltf = '{"asset":{"version":"2.0","generator":"be-gltf-inspect-test"},"scene":0,"scenes":[{"nodes":[0]}],"nodes":[{"mesh":0}],"meshes":[{"primitives":[{"attributes":{"POSITION":0},"indices":1,"mode":4}]}],"accessors":[{"bufferView":0,"componentType":5126,"count":3,"type":"VEC3","min":[0,0,0],"max":[1,1,0]},{"bufferView":1,"componentType":5123,"count":3,"type":"SCALAR"}],"bufferViews":[{"buffer":0,"byteOffset":0,"byteLength":36},{"buffer":0,"byteOffset":36,"byteLength":6}],"buffers":[{"byteLength":42,"uri":"tri.bin"}]}'
    $gltfDir = Join-Path $base 'gltf'
    [void][IO.Directory]::CreateDirectory($gltfDir)
    Write-Utf8 (Join-Path $gltfDir 'tri.gltf') $jsonGltf
    [IO.File]::WriteAllBytes((Join-Path $gltfDir 'tri.bin'), $bin)

    $jsonGlb = '{"asset":{"version":"2.0","generator":"be-gltf-inspect-glb"},"scene":0,"scenes":[{"nodes":[0]}],"nodes":[{"mesh":0}],"meshes":[{"primitives":[{"attributes":{"POSITION":0},"indices":1,"mode":4}]}],"accessors":[{"bufferView":0,"componentType":5126,"count":3,"type":"VEC3","min":[0,0,0],"max":[1,1,0]},{"bufferView":1,"componentType":5123,"count":3,"type":"SCALAR"}],"bufferViews":[{"buffer":0,"byteOffset":0,"byteLength":36},{"buffer":0,"byteOffset":36,"byteLength":6}],"buffers":[{"byteLength":42}]}'
    $jsonBytes = [Text.Encoding]::UTF8.GetBytes($jsonGlb)
    $jsonList = [Collections.Generic.List[byte]]::new($jsonBytes)
    while ($jsonList.Count % 4 -ne 0) { $jsonList.Add([byte]32) }
    $binList = [Collections.Generic.List[byte]]::new($bin)
    while ($binList.Count % 4 -ne 0) { $binList.Add([byte]0) }
    $glbDir = Join-Path $base 'glb'
    [void][IO.Directory]::CreateDirectory($glbDir)
    $ms = [IO.MemoryStream]::new()
    $bw = [IO.BinaryWriter]::new($ms)
    $total = 12 + 8 + $jsonList.Count + 8 + $binList.Count
    $bw.Write([uint32]0x46546C67)
    $bw.Write([uint32]2)
    $bw.Write([uint32]$total)
    $bw.Write([uint32]$jsonList.Count)
    $bw.Write([uint32]0x4E4F534A)
    $bw.Write($jsonList.ToArray())
    $bw.Write([uint32]$binList.Count)
    $bw.Write([uint32]0x004E4942)
    $bw.Write($binList.ToArray())
    $bw.Flush()
    [IO.File]::WriteAllBytes((Join-Path $glbDir 'tri.glb'), $ms.ToArray())

    $badDir = Join-Path $base 'bad'
    [void][IO.Directory]::CreateDirectory($badDir)
    Write-Utf8 (Join-Path $badDir 'bad.gltf') '{"asset":{"version":"1.0"}}'
    $badUri = $jsonGltf.Replace('"uri":"tri.bin"', '"uri":"../tri.bin"')
    Write-Utf8 (Join-Path $badDir 'baduri.gltf') $badUri
    [ordered]@{
        Base = 'build/cross-gltf-inspect'
        Gltf = 'build/cross-gltf-inspect/gltf/tri.gltf'
        Glb = 'build/cross-gltf-inspect/glb/tri.glb'
        Bad = 'build/cross-gltf-inspect/bad/bad.gltf'
        BadUri = 'build/cross-gltf-inspect/bad/baduri.gltf'
    }
}
function Assert-GltfInspectSummary([string]$Json, [string]$Container, [string]$Generator) {
    $line = ($Json -split "`n" | Where-Object { $_ -match '^\{"format":"blackengine\.gltf-inspect/1"' } | Select-Object -Last 1)
    if (!$line) { throw "Missing glTF inspect JSON line: $Json" }
    $o = $line.Trim() | ConvertFrom-Json -DateKind String
    $expectedExternal = if ($Container -ceq 'gltf') { 1 } else { 0 }
    if ($o.format -cne 'blackengine.gltf-inspect/1' -or !$o.ok -or $o.container -cne $Container -or
        $o.version -cne '2.0' -or $o.generator -cne $Generator -or $o.scene -ne 0 -or
        $o.scenes -ne 1 -or $o.nodes -ne 1 -or $o.meshes -ne 1 -or $o.primitives -ne 1 -or
        $o.vertices -ne 3 -or $o.triangles -ne 1 -or $o.materials -ne 0 -or
        $o.textures -ne 0 -or $o.images -ne 0 -or $o.samplers -ne 0 -or $o.animations -ne 0 -or
        $o.skins -ne 0 -or $o.cameras -ne 0 -or $o.accessors -ne 2 -or $o.buffers -ne 1 -or
        $o.externalBuffers -ne $expectedExternal) {
        throw "Unexpected glTF inspect summary: $Json"
    }
}