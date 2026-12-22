#requires -Version 7.5
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
. "$PSScriptRoot/gltf-fixtures.ps1"
$be = "$PSScriptRoot/be.ps1"
$rejections = 0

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
    throw "Accepted invalid glTF asset: $Pattern"
}

$run = New-BeRunCache
try {
    $p = $run.FullName
    Write-Utf8 "$p/blackengine.project.json" '{"format":"blackengine.project/1","name":"gltf-test"}'
    $fx = New-GltfInspectFixtures $p
    [void][IO.Directory]::CreateDirectory("$p/assets/models")
    Copy-Item -LiteralPath (Join-Path $p "$($fx.Gltf)") -Destination "$p/assets/models/tri.gltf"
    Copy-Item -LiteralPath (Join-Path $p "$($fx.Base)/gltf/tri.bin") -Destination "$p/assets/models/tri.bin"
    Copy-Item -LiteralPath (Join-Path $p "$($fx.Glb)") -Destination "$p/assets/models/tri.glb"

    # Validate before the first successful project-wide ensure can create any sidecars.
    Assert-Fails { Invoke-Be @('asset', 'gltf', $p, 'assets/models/tri.glb', '--skin') } 'Usage: be asset'
    Assert-Fails { Invoke-Be @('asset', 'gltf', $p, 'assets/models/tri.gltf', '--skinned') } '--skinned requires a \.glb'
    Assert-Fails { Invoke-Be @('asset', 'gltf', $p, 'assets/models/tri.glb', '--skinned') } 'Invalid skinned GLB: .*skin'
    Assert-True (@(Get-ChildItem -LiteralPath "$p/assets" -Recurse -Filter '*.meta').Count -eq 0) 'Rejected skin created sidecars'

    $gltf = Invoke-Be @('asset', 'gltf', $p, 'assets/models/tri.gltf')
    Assert-True ($gltf.format -ceq 'blackengine.gltf/1' -and $gltf.action -ceq 'inspect' -and $gltf.asset -ceq 'assets/models/tri.gltf' -and
        $gltf.container -ceq 'gltf' -and $gltf.version -ceq '2.0' -and $gltf.generator -ceq 'be-gltf-inspect-test' -and
        $gltf.scene -eq 0 -and $gltf.scenes -eq 1 -and $gltf.nodes -eq 1 -and $gltf.meshes -eq 1 -and $gltf.primitives -eq 1 -and
        $gltf.vertices -eq 3 -and $gltf.triangles -eq 1 -and $gltf.accessors -eq 2 -and $gltf.buffers -eq 1 -and $gltf.externalBuffers -eq 1 -and
        $gltf.bytes -eq (Get-Item -LiteralPath "$p/assets/models/tri.gltf").Length -and
        $gltf.sha256 -ceq (Get-FileHash -LiteralPath "$p/assets/models/tri.gltf" -Algorithm SHA256).Hash.ToLowerInvariant() -and
        $gltf.guid -cmatch '\A[0-9a-f]{12}4[0-9a-f]{3}[89ab][0-9a-f]{15}\z') "Wrong glTF inspect result: $($gltf | ConvertTo-Json -Compress)"
    Assert-True (Test-Path -LiteralPath "$p/assets/models/tri.gltf.meta" -PathType Leaf) 'glTF .meta sidecar missing'

    $glb = Invoke-Be @('asset', 'gltf', $p, 'assets/models/tri.glb')
    Assert-True ($glb.format -ceq 'blackengine.gltf/1' -and $glb.container -ceq 'glb' -and $glb.generator -ceq 'be-gltf-inspect-glb' -and
        $glb.vertices -eq 3 -and $glb.triangles -eq 1 -and $glb.externalBuffers -eq 0 -and
        (Test-Path -LiteralPath "$p/assets/models/tri.glb.meta" -PathType Leaf)) "Wrong GLB inspect result: $($glb | ConvertTo-Json -Compress)"

    $verify = Invoke-Be @('asset', 'verify', $p)
    Assert-True ($verify.assets -eq 3 -and $verify.guids -eq 3) "Verify counts wrong: $($verify | ConvertTo-Json -Compress)"

    $again = Invoke-Be @('asset', 'gltf', $p, 'assets/models/tri.gltf')
    Assert-True ($again.guid -ceq $gltf.guid -and $again.sha256 -ceq $gltf.sha256) 'Repeat glTF inspect changed identity or digest'

    Copy-Item -LiteralPath "$PSScriptRoot/../examples/ChronoArena/assets/Warrior.glb" -Destination "$p/assets/models/Warrior.glb"
    $skinArgs = @('asset', 'gltf', $p, 'assets/models/Warrior.glb', '--skinned')
    $skin = Invoke-Be $skinArgs
    Assert-True ($skin.skinned -and $skin.container -ceq 'glb' -and $skin.externalBuffers -eq 0 -and
        $skin.skins -eq 1 -and $skin.joints -eq 29 -and $skin.vertices -eq 4174 -and $skin.triangles -eq 3728 -and
        $skin.images -eq 1 -and $skin.textures -eq 1 -and $skin.texturePixels -eq 65536 -and $skin.drawsAt60Joints -eq 1 -and
        $skin.animations -eq 9 -and $skin.sampledClips -eq 9 -and !$skin.clipsTruncated -and $skin.clips.Count -eq 9 -and
        $skin.clips[0].index -eq 0 -and $skin.clips[0].name -ceq 'Idle' -and !$skin.clips[0].nameOmitted -and
        $skin.clips[0].durationSeconds -eq 1 -and $skin.clips[8].index -eq 8 -and $skin.clips[8].name -ceq 'Deflected' -and
        $skin.fingerprint -cmatch "^$($skin.bytes)-[0-9]+$" -and (Test-Path -LiteralPath "$p/assets/models/Warrior.glb.meta" -PathType Leaf)
    ) "Wrong skinned GLB inspect result: $($skin | ConvertTo-Json -Depth 6 -Compress)"
    $repeat = Invoke-Be $skinArgs
    Assert-True ($repeat.guid -ceq $skin.guid -and $repeat.sha256 -ceq $skin.sha256 -and $repeat.fingerprint -ceq $skin.fingerprint
    ) 'Repeat skinned inspect changed identity or digest'

    Assert-Fails { Invoke-Be @('asset', 'gltf', $p, 'assets/models/tri.bin') } 'Expected a \.gltf or \.glb asset'
    Assert-Fails { Invoke-Be @('asset', 'gltf', $p, 'assets/../tri.gltf') } 'Invalid asset path'
    Assert-Fails { Invoke-Be @('asset', 'gltf', $p, 'assets/models~/tri.glb') } 'Invalid asset path'
    Assert-Fails { Invoke-Be @('asset', 'gltf', $p, 'assets/models/tri.glb~') } 'Invalid asset path'
    Assert-Fails { Invoke-Be @('asset', 'gltf', $p, 'assets/models/missing.glb') } 'not found'
    Copy-Item -LiteralPath (Join-Path $p "$($fx.Bad)") -Destination "$p/assets/models/bad.gltf"
    Assert-Fails { Invoke-Be @('asset', 'gltf', $p, 'assets/models/bad.gltf') } 'Invalid glTF|failed|exit'
    Assert-True (!(Test-Path -LiteralPath "$p/assets/models/bad.gltf.meta")) 'Rejected glTF created a .meta sidecar'
    Copy-Item -LiteralPath (Join-Path $p "$($fx.BadUri)") -Destination "$p/assets/models/baduri.gltf"
    Assert-Fails { Invoke-Be @('asset', 'gltf', $p, 'assets/models/baduri.gltf') } 'Invalid glTF buffer uri|failed|exit'
    Assert-True (!(Test-Path -LiteralPath "$p/assets/models/baduri.gltf.meta")) 'Bad URI glTF created a .meta sidecar'

    Copy-Item -LiteralPath "$p/assets/models/tri.glb" -Destination "$p/assets/models/tri2.glb"
    $sceneHead = '{"format":"be.scene/1","camera":{"eye":[0,0,5],"target":[0,0,0],"fov":60},"sun":{"direction":[0,-1,0],"intensity":1,"ambient":0.2},"nodes":['
    $node1 = '{"id":1,"name":"Model","mesh":"models/tri.glb","rgb":"FFFFFF","position":[0,0,0],"scale":[1,1,1]}'
    $node2 = '{"id":2,"name":"Model2","mesh":"models/tri2.glb","rgb":"FFFFFF","position":[2,0,0],"scale":[1,1,1]}'
    Write-Utf8 "$p/assets/main.scene" ($sceneHead + $node1 + ']}')
    $null = & "$PSScriptRoot/read-scene.ps1" -Scene "$p/assets/main.scene" -InspectGltf
    Assert-Fails { & "$PSScriptRoot/read-scene.ps1" -Scene "$p/assets/main.scene" -InspectGltf -GltfMaxVertices 2 } 'GLB geometry budget exceeded: vertices 3 > 2'
    Write-Utf8 "$p/assets/main.scene" ($sceneHead + $node1 + ',' + $node2 + ']}')
    Assert-Fails { & "$PSScriptRoot/read-scene.ps1" -Scene "$p/assets/main.scene" -InspectGltf -GltfMaxTriangles 1 } 'GLB geometry budget exceeded: triangles 2 > 1'
    Copy-Item -LiteralPath "$p/assets/models/bad.gltf" -Destination "$p/assets/models/bad.glb"
    Write-Utf8 "$p/assets/main.scene" ($sceneHead + '{"id":1,"name":"Bad","mesh":"models/bad.glb","rgb":"FFFFFF","position":[0,0,0],"scale":[1,1,1]}' + ']}')
    Assert-Fails { & "$PSScriptRoot/read-scene.ps1" -Scene "$p/assets/main.scene" -InspectGltf } 'GLB geometry inspect failed|Invalid glTF'

    [ordered]@{ format = 'blackengine.gltf-asset-test/1'; ok = $true; gltfTriangles = $gltf.triangles; glbTriangles = $glb.triangles;
        gltfBytes = $gltf.bytes; guid = $gltf.guid; skinnedJoints = $skin.joints; sampledClips = $skin.sampledClips;
        fingerprint = $skin.fingerprint; skinnedGuid = $skin.guid; rejections = $rejections } | ConvertTo-Json -Compress
} finally {
    Close-BeRunCache $run
}
