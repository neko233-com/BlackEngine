#requires -Version 7.5
param([Parameter(Mandatory,Position=0)][string]$Scene,[ValidateRange(1,65535)][int]$StateId,
      [ref]$Dependencies, [switch]$InspectModels, [switch]$InspectActors, [switch]$WorldSpace,
      [switch]$InspectGltf, [ValidateRange(1,100000000)][long]$GltfMaxVertices = 2000000,
      [ValidateRange(1,100000000)][long]$GltfMaxTriangles = 4000000)
$ErrorActionPreference = 'Stop'
function Check-Number($n, $min, $max) {
    if ($n -isnot [long] -and $n -isnot [double] -or ![double]::IsFinite($n) -or $n -lt $min -or $n -gt $max) {
        throw "Expected number in [$min,$max]"
    }
}
function Check-Vector($v, $min = -10000) {
    if ($v -isnot [array] -or $v.Length -ne 3) { throw 'Expected a 3D vector' }
    foreach ($n in $v) { Check-Number $n $min 10000 }
}
function Check-Fields($obj, $allowed) {
    if ($obj -isnot [Collections.IDictionary]) { throw 'Expected object' }
    foreach ($k in $obj.psbase.Keys) { if ($k -cnotin $allowed) { throw "Unknown field: $k" } }
}
# Row-major rotation coefficients, matching Bmath.Mat4Trs on column vectors.
function Get-BeSceneBasis($node) {
    $cx=[Math]::Cos([double]$node['pitch']); $sx=[Math]::Sin([double]$node['pitch'])
    $cy=[Math]::Cos([double]$node['yaw']); $sy=[Math]::Sin([double]$node['yaw'])
    $cz=[Math]::Cos([double]$node['roll']); $sz=[Math]::Sin([double]$node['roll'])
    return ,([double[]]@(
        ($cz*$cy), ($cz*$sy*$sx-$sz*$cx), ($cz*$sy*$cx+$sz*$sx),
        ($sz*$cy), ($sz*$sy*$sx+$cz*$cx), ($sz*$sy*$cx-$cz*$sx),
        (-$sy), ($cy*$sx), ($cy*$cx)
    ))
}
function Resolve-SceneParents($nodes) {
    # Only the current branch can own the next row. Popping once per edge
    # also rejects forward references, cycles and noncontiguous subtrees.
    $path = [object[]]::new(33)
    $depth = -1
    foreach ($node in $nodes) {
        $parent = $node['parent']
        $world = $node
        $canParent = [double]$node.scale[0] -eq [double]$node.scale[2]
        if ($null -eq $parent) {
            $depth = 0
        } else {
            if ($parent -isnot [long] -or $parent -lt 0) { throw "Invalid parent for node $($node.id)" }
            while ($depth -ge 0 -and $path[$depth].world.id -ne $parent) { $depth-- }
            if ($depth -lt 0) { throw "Parent $parent is not an open ancestor of node $($node.id)" }
            if ($depth -ge 32) { throw "Scene depth exceeds 32 at node $($node.id)" }
            if (!$path[$depth].canParent) { throw "Parent $parent requires equal X and Z scale" }
            $p = $path[$depth].world
            $node.activeInHierarchy = $p.activeInHierarchy -and $node.active
            if ($p['spin'] -or $node['spin']) { throw "Cannot parent spinning node: $parent -> $($node.id)" }
            if (($node['actor'] ?? 0L) -ne ($p['actor'] ?? 0L)) { throw "Parent actor mismatch for node $($node.id)" }

            if (($node['pitch'] -or $node['roll']) -and $p.scale[0] -ne $p.scale[1]) {
                throw "X/Z rotation requires uniform parent scale at node $($node.id)"
            }
            # Keep source rows local. Only the cooker's private copy is flattened.
            if (!$WorldSpace) { $world = $node.Clone() }
            $basis = Get-BeSceneBasis $p
            $pos = [double[]]::new(3)
            $size = [double[]]::new(3)
            for ($i=0; $i -lt 3; $i++) {
                $pos[$i] = [double]$p.scale[$i] * $node.position[$i]
                $size[$i] = [double]$p.scale[$i] * $node.scale[$i]
            }
            $world.position = @(for ($i=0; $i -lt 3; $i++) {
                $p.position[$i] + $basis[3*$i]*$pos[0] + $basis[3*$i+1]*$pos[1] + $basis[3*$i+2]*$pos[2]
            })
            $world.scale = $size
            if (!$p['pitch'] -and !$p['roll'] -and !$node['roll']) {
                $world.yaw = [double]$p['yaw'] + [double]$node['yaw']
            } else {
                $child = Get-BeSceneBasis $node
                $r = [double[]]::new(9)
                for ($i=0; $i -lt 9; $i+=3) {
                    for ($j=0; $j -lt 3; $j++) {
                        $r[$i+$j]=$basis[$i]*$child[$j]+$basis[$i+1]*$child[$j+3]+$basis[$i+2]*$child[$j+6]
                    }
                }
                $horizontal=[Math]::Sqrt($r[0]*$r[0]+$r[3]*$r[3])
                $world.yaw=[Math]::Atan2(-$r[6],$horizontal)
                if ($horizontal -lt 1e-11) {
                    $world.pitch=[Math]::Atan2(-$r[5],$r[4])
                    $world.roll=0.0
                } else {
                    $world.pitch=[Math]::Atan2($r[7],$r[8])
                    $world.roll=[Math]::Atan2($r[3],$r[0])
                }
            }
            try {
                Check-Vector $world.position
                Check-Vector $world.scale 0.0001
                Check-Number $world.yaw -10000 10000
            } catch { throw "Invalid world transform for node $($node.id): $_" }
            $depth++
        }
        if ($WorldSpace) { $node.Remove('parent') }
        $path[$depth] = @{world=$world;canParent=$canParent}
    }
}
function State-Number($row,[string]$name,[long]$min,[long]$max) {
    if ($min -le 0 -and !$row.Contains($name)) { return 0 }
    $v = $row[$name]
    if ($v -isnot [long] -or $v -lt $min -or $v -gt $max) { throw "Invalid behavior $name" }
    return [int]$v
}
function Behavior-Words($table) {
    Check-Fields $table @('key','initial','states')
    if ($table.states -isnot [array] -or $table.states.Count -notin 1..12) { throw 'Invalid behavior states' }
    $words = [int[]]::new(99)
    $words[0] = -16777216
    $words[1] = State-Number $table key 1 65535
    $words[2] = State-Number $table initial 1 65535
    $states = [Collections.Generic.SortedDictionary[int,object]]::new()
    foreach ($row in $table.states) {
        Check-Fields $row @('id','primary','secondary','after','next','speed','rgb','lift')
        $id = State-Number $row id 1 65535
        if ($states.ContainsKey($id)) { throw 'Duplicate behavior id' }
        $states.Add($id,$row)
    }
    if (!$states.ContainsKey($words[2])) { throw 'Missing behavior initial' }
    $i = 3
    foreach ($id in $states.Keys) {
        $row = $states[$id]
        $words[$i] = $id
        $k = $i + 1
        foreach ($name in 'primary','secondary','after','next') {
            $target = State-Number $row $name 0 65535
            if ($name -ne 'after' -and $target -and !$states.ContainsKey($target)) { throw "Missing behavior target $target" }
            $words[$k++] = $target
        }
        if (($words[$i+3] -eq 0) -ne ($words[$i+4] -eq 0)) { throw 'Invalid behavior deadline' }
        $words[$i+5] = State-Number $row speed -30 30
        $words[$i+6] = -1
        if ($row.Contains('rgb')) {
            if ($row.rgb -isnot [string] -or $row.rgb -cnotmatch '\A[A-Fa-f0-9]{6}\z') { throw 'Invalid behavior rgb' }
            $words[$i+6] = [Convert]::ToInt32($row.rgb,16)
        }
        $words[$i+7] = State-Number $row lift -10000 10000
        $i += 8
    }
    return ,$words
}
function Check-SceneKeys([Text.Json.JsonElement]$value) {
    # PowerShell 7.5 / .NET 9 has no AllowDuplicateProperties switch.
    if ($value.ValueKind -eq 'Object') {
        $keys = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        foreach ($prop in $value.EnumerateObject()) {
            if (!$keys.Add($prop.Name)) { throw "Duplicate scene property $($prop.Name)" }
            Check-SceneKeys $prop.Value
        }
    } elseif ($value.ValueKind -eq 'Array') {
        foreach ($element in $value.EnumerateArray()) { Check-SceneKeys $element }
    }
}
$script:sceneGuidBase = $null
$script:sceneGuidMap = $null
function Resolve-SceneGuidAsset([string]$Base, [string]$Guid) {
    if ($null -eq $script:sceneGuidMap -or $script:sceneGuidBase -cne $Base) {
        $map = [Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
        $stack = [Collections.Generic.Stack[string]]::new()
        $stack.Push($Base)
        $count = 0
        $opts = [Text.Json.JsonDocumentOptions]::new()
        $opts.MaxDepth = 4
        while ($stack.Count) {
            $dir = $stack.Pop()
            foreach ($entry in Get-ChildItem -LiteralPath $dir -Force) {
                if ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'No model links' }
                $rel = [IO.Path]::GetRelativePath($Base,$entry.FullName).Replace('\','/')
                if ($rel.Length -gt 4089 -or $entry.Name.Length -gt 255) { throw 'Asset metadata path too long' } # assets/ + relative <= 4096 UTF-16 units
                if ($entry.PSIsContainer) {
                    $stack.Push($entry.FullName)
                    continue
                }
                if (!$entry.Name.EndsWith('.meta',[StringComparison]::Ordinal)) { continue }
                $count++
                if ($count -gt 65536) { throw 'Too many asset metadata files' }
                if ($entry.Length -gt 1024) { throw "Invalid asset metadata: $rel" }
                $body = [IO.File]::ReadAllText($entry.FullName,[Text.UTF8Encoding]::new($false,$true))
                $metaDoc = $null
                try {
                    $metaDoc = [Text.Json.JsonDocument]::Parse($body,$opts)
                    if ($metaDoc.RootElement.ValueKind -ne [Text.Json.JsonValueKind]::Object) { throw 'Expected object' }
                    $keys = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
                    $fmt = $null; $g = $null
                    foreach ($p in $metaDoc.RootElement.EnumerateObject()) {
                        if (!$keys.Add($p.Name)) { throw "Duplicate metadata property: $($p.Name)" }
                        if ($p.Name -ceq 'format' -and $p.Value.ValueKind -eq [Text.Json.JsonValueKind]::String) { $fmt = $p.Value.GetString() }
                        elseif ($p.Name -ceq 'guid' -and $p.Value.ValueKind -eq [Text.Json.JsonValueKind]::String) { $g = $p.Value.GetString() }
                        else { throw "Unexpected metadata property: $($p.Name)" }
                    }
                    if ($keys.Count -ne 2 -or $fmt -cne 'be.asset/1' -or $g -isnot [string] -or
                        $g -cnotmatch '\A[0-9a-f]{12}4[0-9a-f]{3}[89ab][0-9a-f]{15}\z') { throw 'Invalid metadata format or GUID' }
                } catch {
                    throw "Invalid asset metadata \${rel}: $($_.Exception.Message)"
                } finally { if ($metaDoc) { $metaDoc.Dispose() } }
                if ($map.ContainsKey($g)) { throw "Duplicate asset GUID \${g}: $($map[$g]) and $rel" }
                $owner = $rel.Substring(0,$rel.Length-5)
                if (!$owner) { throw "Invalid asset metadata: $rel" }
                $map.Add($g,$owner)
            }
        }
        $script:sceneGuidBase = $Base
        $script:sceneGuidMap = $map
    }
    if (!$script:sceneGuidMap.ContainsKey($Guid)) { throw "Unknown asset GUID: $Guid" }
    return $script:sceneGuidMap[$Guid]
}

$file = Get-Item -LiteralPath $Scene
if ($file.PSIsContainer -or $file.Length -gt 8388608) { throw 'Expected a scene up to 8 MiB' }
$text = [IO.File]::ReadAllText($file.FullName,[Text.UTF8Encoding]::new($false,$true))
$options = [Text.Json.JsonDocumentOptions]::new()
$options.MaxDepth = 8
$nativeCheck = $null -ne $options.PSObject.Properties['AllowDuplicateProperties']
if ($nativeCheck) { $options.AllowDuplicateProperties = $false }
$parsed = [Text.Json.JsonDocument]::Parse($text,$options)
try { if (!$nativeCheck) { Check-SceneKeys $parsed.RootElement } } finally { $parsed.Dispose() }
$doc = ConvertFrom-Json -InputObject $text -AsHashtable -DateKind String -Depth 8 -NoEnumerate
Check-Fields $doc @('format','camera','sun','nodes','behavior')
if ($doc.Contains('behavior')) {
    $authored = $doc.behavior
    $doc.behavior = Behavior-Words $authored
}
if ($doc.format -isnot [string] -or $doc.format -cne 'be.scene/1' -or $doc.nodes -isnot [array] -or $doc.nodes.Count -lt 1 -or $doc.nodes.Count -gt 16384) { throw 'Expected be.scene/1 with 1..16384 nodes' }
Check-Fields $doc.camera @('eye','target','fov')
Check-Fields $doc.sun @('direction','intensity','ambient')
Check-Vector $doc.camera.eye
Check-Vector $doc.camera.target
Check-Vector $doc.sun.direction
if ($doc.camera.eye[0] -eq $doc.camera.target[0] -and $doc.camera.eye[2] -eq $doc.camera.target[2]) { throw 'Degenerate camera' }
if (!($doc.sun.direction | Where-Object { $_ -ne 0 })) { throw 'Zero light direction' }
Check-Number $doc.camera.fov 1 175
Check-Number $doc.sun.intensity 0 8
Check-Number $doc.sun.ambient 0 1
$ids = [Collections.Generic.HashSet[long]]::new()
$models = [Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
$modelBytes = 0L
$hasParentField = $false
foreach ($node in $doc.nodes) {
    Check-Fields $node @('id','name','mesh','meshIndex','material','rgb','position','scale','pitch','yaw','roll','layer','spin','tint','actor','parent','active')
    if ($node.Contains('parent')) { $hasParentField = $true }
    if ($node['id'] -isnot [long] -or $node.id -lt 0 -or !$ids.Add($node.id)) { throw "Invalid or duplicate node id: $($node['id'])" }
    if (!$node.Contains('active')) { $node.active = $true }
    if ($node.active -isnot [bool]) { throw "Invalid active for node $($node.id)" }
    $node.activeInHierarchy = $node.active
    if ($node.Contains('actor') -and ($node.actor -isnot [long] -or $node.actor -lt 0 -or $node.actor -gt 16)) {
        throw "Invalid actor for node $($node.id)"
    }
    if ($node['name'] -isnot [string] -or !$node.name -or $node['mesh'] -isnot [string]) { throw "Invalid node $($node.id)" }
    Check-Vector $node['position']
    Check-Vector $node['scale'] 0.0001
    foreach ($angle in 'pitch','yaw','roll') {
        if ($node.Contains($angle)) { Check-Number $node[$angle] -10000 10000 }
    }
    if ($node.mesh -ceq 'empty') {
        # ID 1 has special renderer defaults, but an empty object never has
        # a renderer. Its actor only constrains parent/child compatibility.
        foreach ($key in 'material','rgb','layer','spin','tint','meshIndex') {
            if ($node.Contains($key)) { throw "Empty node $($node.id) cannot specify $key" }
        }
        continue
    }
    if ($node.Contains('material')) {
        if ($node.material -isnot [bool] -or $node.material) { throw "Expected material:false for node $($node.id)" }
        foreach ($key in 'rgb','layer','spin','tint') {
            if ($node.Contains($key)) { throw "Node $($node.id) with material:false cannot specify $key" }
        }
        # Normalize before legacy ID 1 defaults and hierarchy validation.
        # Both primitive and GLB emitters consume the same transient fields.
        $node.rgb = 'FFFFFF'
        $node.layer = 0L
        $node.spin = $false
        $node.tint = $false
    }
    if ($node['rgb'] -isnot [string] -or $node.rgb -cnotmatch '\A[0-9a-fA-F]{6}\z') { throw "Invalid node $($node.id)" }
    $mmdSource=$false
    if ($node.mesh.StartsWith('guid:', [StringComparison]::Ordinal)) {
        if ($node.mesh -cnotmatch '\Aguid:([0-9a-f]{12}4[0-9a-f]{3}[89ab][0-9a-f]{15})\z') { throw "Invalid GUID source for node $($node.id)" }
        $guidName = $Matches[1]
        $resolved = Resolve-SceneGuidAsset $file.DirectoryName $guidName
        $mmdSource=$resolved -imatch '\.pm[dx]\z'
        if (!$mmdSource -and $resolved -cnotmatch '\.glb\z') { throw 'Invalid model path' }
        $node.mesh = $resolved
    }
    if ($mmdSource -or $node.mesh -cmatch '\.glb\z') {
        if (!$node.Contains('meshIndex')) { $node.meshIndex = 0L }
        if ($node.meshIndex -isnot [long] -or $node.meshIndex -lt 0 -or $node.meshIndex -gt 4095) { throw 'Invalid meshIndex' }
        if ($mmdSource -and $node.meshIndex -ne 0) { throw 'MMD scene meshIndex must be zero' }
        if (!$models.ContainsKey($node.mesh)) {
            $path = $file.DirectoryName
            foreach ($part in $node.mesh.Split('/')) {
                if ($part -cnotmatch '\A[\p{L}\p{N}_-][\p{L}\p{N}_. -]*\z' -or $part -match '[. ]\z' -or
                    $part -match '\A(con|prn|aux|nul|conin\$|conout\$|(?:com|lpt)[0-9¹²³])\s*(\.|\z)') { throw 'Invalid model path' }
                $path = [IO.Path]::Combine($path,$part)
                if ([IO.File]::GetAttributes($path) -band [IO.FileAttributes]::ReparsePoint) { throw 'No model links' }
            }
            $source = [IO.FileInfo]::new($path)
            if ($mmdSource -and $source.Length -gt 16MB) { throw 'MMD source exceeds 16 MiB' }
            $modelBytes += $source.Length
            if ($source.Length -gt 33554432 -or $modelBytes -gt 67108864 -or $models.Count -ge 64) { throw 'GLB source budget exceeded' }
            $models.Add($node.mesh,$path)
        }
    } elseif ($node.mesh -cnotin @('cube','plane','pyramid') -or $node.Contains('meshIndex')) { throw "Invalid node $($node.id)" }
    if (!$node.Contains('layer')) { $node.layer = [long]($node.id -eq 1) }
    if ($node.layer -isnot [long] -or $node.layer -lt 0 -or $node.layer -gt 64) { throw "Invalid layer for node $($node.id)" }
    foreach ($flag in 'spin','tint') {
        if (!$node.Contains($flag)) { $node[$flag] = $node.id -eq 1 }
        if ($node[$flag] -isnot [bool]) { throw "Invalid $flag for node $($node.id)" }
    }
    $node.color = [Convert]::ToInt32($node.rgb,16)
}
if ($hasParentField) { Resolve-SceneParents $doc.nodes }
if ($InspectGltf) {
    . "$PSScriptRoot/gltf-tool.ps1"
    $totalVertices = 0L
    $totalTriangles = 0L
    foreach ($modelRel in $models.Keys) {
        try {
            if ($modelRel -imatch '\.pm[dx]\z') {
                $summary=Invoke-MmdInspect $models[$modelRel]
                $summary.vertices=$summary.sourceVertices
                if ($summary.vertices -gt 65536 -or $summary.triangles -gt 65536) { throw 'Static MMD scene geometry exceeds limits' }
            } else { $summary = Invoke-GltfInspect $models[$modelRel] }
        }
        catch { throw "GLB geometry inspect failed: $modelRel`n$($_.Exception.Message)" }
        if ($summary.vertices -isnot [long] -or $summary.vertices -lt 0 -or $summary.triangles -isnot [long] -or $summary.triangles -lt 0) {
            throw "Invalid GLB geometry summary: $modelRel"
        }
        $totalVertices += $summary.vertices
        $totalTriangles += $summary.triangles
        if ($totalVertices -gt $GltfMaxVertices) {
            throw "GLB geometry budget exceeded: vertices $totalVertices > $GltfMaxVertices"
        }
        if ($totalTriangles -gt $GltfMaxTriangles) {
            throw "GLB geometry budget exceeded: triangles $totalTriangles > $GltfMaxTriangles"
        }
    }
}
if ($null -ne $Dependencies) { $Dependencies.Value = [string[]]$models.Values }
if ($InspectActors) {
    $rows = @(foreach ($node in $doc.nodes) {
        if ($node.activeInHierarchy -and $node.mesh -cne 'empty' -and $node.Contains('actor') -and $node.actor) { [ordered]@{id=$node.id;name=$node.name;actor=$node.actor} }
    })
    ConvertTo-Json -InputObject $rows -Compress
    return
}
if ($InspectModels) {
    $rows = @(foreach ($node in $doc.nodes) {
        if ($node.activeInHierarchy -and $node.Contains('meshIndex')) {
            [ordered]@{id=$node.id;name=$node.name;mesh=$node.mesh;meshIndex=$node.meshIndex}
        }
    })
    ConvertTo-Json -InputObject $rows -Compress
    return
}
if ($StateId) {
    if (!$doc.Contains('behavior')) { throw 'Scene has no behavior table' }
    $target = $null
    $incoming = @(foreach ($row in $authored.states) {
        if ($row.id -eq $StateId) { $target = $row }
        foreach ($field in 'primary','secondary','next') {
            if ($row[$field] -eq $StateId) { "$($row.id).$field" }
        }
    })
    if (!$target) { throw "Unknown behavior state $StateId" }
    [ordered]@{key=$authored.key;initial=$authored.initial;state=$target;incoming=$incoming} | ConvertTo-Json -Depth 4 -Compress
    return
}
$doc
