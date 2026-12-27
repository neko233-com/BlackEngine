#requires -Version 7.5
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
$be="$PSScriptRoot/be.ps1"
$time=[Diagnostics.Stopwatch]::StartNew()
$rejections=[Collections.Generic.List[string]]::new()
function Get-Digest([string]$File){(Get-FileHash -LiteralPath $File).Hash.ToLowerInvariant()}
function Write-Utf8([string]$Path,[string]$Text){
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Path))
    [IO.File]::WriteAllText($Path,$Text,[Text.UTF8Encoding]::new($false))
}
function Copy-Project([string]$Source,[string]$Destination){
    Copy-Item -LiteralPath $Source -Destination $Destination -Recurse -Force
}
function Invoke-Be([string[]]$Arguments){
    $raw=@(& $be @Arguments)
    if($raw.Count -ne 1){throw "Expected one JSON line, got $($raw.Count): $($raw -join ' | ')"}
    return ($raw[0] | ConvertFrom-Json -DateKind String)
}
function Assert-Rejection([string]$Name,[scriptblock]$Case,[string]$Pattern){
    try { $null=& $Case } catch {
        if($_.Exception.Message -notmatch $Pattern){throw "Wrong rejection for ${Name}: $($_.Exception.Message)"}
        $rejections.Add($Name)
        return
    }
    throw "Accepted invalid asset operation: $Name"
}
function Assert-True([bool]$Condition,[string]$Message){ if(!$Condition){throw $Message} }
function New-MiniProject([string]$Dir){
    Write-Utf8 "$Dir/blackengine.project.json" (@{format='blackengine.project/1';name='mini';entry='src/main.wang';scene='assets/main.scene';graph='assets/game.graph.json';preview='assets/preview.png'}|ConvertTo-Json)
    Write-Utf8 "$Dir/src/main.wang" '// mini test project'
    Write-Utf8 "$Dir/assets/main.scene" '{"format":"be.scene/1","camera":{"eye":[3,3,6],"target":[0,0,0],"fov":45},"sun":{"direction":[0,-1,-1],"intensity":1,"ambient":0.3},"nodes":[{"id":0,"name":"part","mesh":"models/part.glb","rgb":"FFFFFF","position":[0,0,0],"scale":[1,1,1]}]}'
    Write-Utf8 "$Dir/assets/game.graph.json" '{"format":"blackengine.graph/1","default":"main","assets":{"arena":{"scene":"main.scene"},"tint":{"rgb":"FFFFFF"},"warm":{"texture":"part.layers.json"},"day":{"texture":"pixel.png"}},"packages":{"common":["arena","tint","warm"],"main":["common"],"pixel":["tint","arena","day"]}}'
    Write-Utf8 "$Dir/assets/part.layers.json" '{"format":"be.layers/1","layers":[{"id":1,"source":"base.texture.json"},{"id":2,"source":"top.texture.json"}]}'
    Write-Utf8 "$Dir/assets/base.texture.json" '{"format":"be.texture/1","palette":{".":"FFFFFFFF"},"rows":["."]}'
    Write-Utf8 "$Dir/assets/top.texture.json" '{"format":"be.texture/1","palette":{".":"000000FF"},"rows":["."]}'
    Write-Utf8 "$Dir/assets/items.catalog.json" '[{"id":"part","file":"models/part.glb","sha256":"0000000000000000000000000000000000000000000000000000000000000000"}]'
    [void][IO.Directory]::CreateDirectory("$Dir/assets/models")
    [IO.File]::WriteAllBytes("$Dir/assets/models/part.glb",[byte[]](0x67,0x6C,0x54,0x46,1,2,3,4))
    [IO.File]::WriteAllBytes("$Dir/assets/preview.png",[byte[]](0x89,0x50,0x4E,0x47,0,0,0,0))
    [IO.File]::WriteAllBytes("$Dir/assets/pixel.png",[byte[]](0x89,0x50,0x4E,0x47,1,2,3,4))
}
$run=New-BeRunCache
try{
    $work=$run.FullName
    $p3="$work/template 3d"
    $null=& "$PSScriptRoot/templates.ps1" -Action Create -Id demo3d -ScenePreset models -Project $p3
    # Add an authored catalog and check every asset gets a deterministic metadata sidecar.
    $orbitDigest=Get-Digest "$p3/assets/models/orbit.glb"
    Write-Utf8 "$p3/assets/items.catalog.json" ('[{"id":"orbit","file":"models/orbit.glb","sha256":"'+$orbitDigest+'"}]')
    $assetCount=13
    Write-Utf8 "$p3/assets/_layout.png" "editor reference"
    Write-Utf8 "$p3/assets/ui/_draft/overlay.png" "editor reference"
    $first=Invoke-Be @('asset','ensure',$p3)
    Assert-True (![IO.File]::Exists("$p3/assets/_layout.png.meta") -and ![IO.File]::Exists("$p3/assets/ui/_draft/overlay.png.meta")) 'References received runtime sidecars'
    Assert-True ($first.format -ceq 'blackengine.asset/1' -and $first.action -ceq 'ensure') 'Wrong ensure envelope'
    Assert-True ($first.assets -eq $assetCount -and $first.created -eq $assetCount -and $first.existing -eq 0 -and $first.guids -eq $assetCount) "Wrong ensure counts: $($first|ConvertTo-Json -Compress)"
    $metas=@(Get-ChildItem -LiteralPath "$p3/assets" -Recurse -Filter *.meta -File)
    Assert-True ($metas.Count -eq $assetCount) 'Missing metadata files'
    $metaText=[IO.File]::ReadAllText($metas[0].FullName,[Text.UTF8Encoding]::new($false,$true))
    Assert-True ($metaText -cmatch '\A\{"format":"be\.asset/1","guid":"[0-9a-f]{12}4[0-9a-f]{3}[89ab][0-9a-f]{15}"\}\n\z') 'Metadata serialization differs'
    Assert-True (-not ([IO.File]::ReadAllBytes($metas[0].FullName)[0] -eq 0xEF)) 'Metadata must not carry a BOM'
    $metaHashes=@{}
    foreach($m in $metas){$metaHashes[$m.FullName]=Get-Digest $m.FullName}
    $second=Invoke-Be @('asset','ensure',$p3)
    Assert-True ($second.created -eq 0 -and $second.existing -eq $assetCount) 'Ensure was not idempotent'
    foreach($m in $metas){ Assert-True ((Get-Digest $m.FullName) -ceq $metaHashes[$m.FullName]) 'Ensure rewrote an existing sidecar' }
    $verify=Invoke-Be @('asset','verify',$p3)
    Assert-True ($verify.format -ceq 'blackengine.asset/1' -and $verify.assets -eq $assetCount -and $verify.references -eq 27) "Wrong verify result: $($verify|ConvertTo-Json -Compress)"
    $orbit=Invoke-Be @('asset','resolve',$p3,'assets/models/orbit.glb')
    Assert-True ($orbit.guid -cmatch '^[0-9a-f]{32}$' -and $orbit.path -ceq 'assets/models/orbit.glb') 'Resolve by path failed'
    $byGuid=Invoke-Be @('asset','resolve',$p3,$orbit.guid)
    Assert-True ($byGuid.path -ceq 'assets/models/orbit.glb') 'Resolve by GUID failed'
    $refs=Invoke-Be @('asset','refs',$p3,'assets/models/orbit.glb')
    Assert-True ($refs.count -eq 9 -and @($refs.references).Count -eq 9) "Expected 9 orbit references, got $($refs.count)"
    Assert-True (@($refs.references | Where-Object { $_.file -ceq 'assets/items.catalog.json' }).Count -eq 1) 'Catalog reference missing'

    # Move a model into a new subdirectory: every scene and catalog path is rewritten.
    # JSON object order is unrelated to its schema. Keep the real scene with
    # its format field last so a refactor cannot silently miss the mesh rows.
    $mainScene="$p3/assets/main.scene"
    $scene=Get-Content -LiteralPath $mainScene -Raw | ConvertFrom-Json -AsHashtable
    [void]$scene.Remove('format')
    $scene['format']='be.scene/1'
    Write-Utf8 $mainScene ($scene | ConvertTo-Json -Depth 24 -Compress)
    $sceneHash=Get-Digest $mainScene
    $catalogHash=Get-Digest "$p3/assets/items.catalog.json"
    $manifestHash=Get-Digest "$p3/blackengine.project.json"
    $orbitMetaDigest=Get-Digest "$p3/assets/models/orbit.glb.meta"
    $previewArgs=@('asset','move',$p3,$orbit.guid,'assets/art/characters/orbit.glb','--preview')
    $plan=Invoke-Be $previewArgs
    Assert-True (!$plan.applied -and $plan.planSha256 -cmatch '\A[0-9a-f]{64}\z' -and $plan.references -eq 9 -and $plan.files -eq 2) 'Invalid move preview'
    Assert-True ($plan.changes.Count -eq 9 -and $plan.documents.Count -eq 2 -and $plan.metaSha256 -ceq $orbitMetaDigest -and
        @($plan.changes | Where-Object { $_.before -ceq 'models/orbit.glb' -and $_.after -ceq 'art/characters/orbit.glb' }).Count -eq 9) 'Preview omitted exact reference changes'
    Assert-True (!(Test-Path "$p3/assets/art") -and (Get-Digest $mainScene) -ceq $sceneHash -and
        (Get-Digest "$p3/assets/items.catalog.json") -ceq $catalogHash) 'Move preview changed the project'
    Assert-True ((Invoke-Be $previewArgs).planSha256 -ceq $plan.planSha256) 'Unchanged preview digest differs'
    $applyArgs=@('asset','move',$p3,'assets/models/orbit.glb','assets/art/characters/orbit.glb','--apply','--expect',$plan.planSha256)
    $sourceScene=[IO.File]::ReadAllText($mainScene)
    Write-Utf8 $mainScene ($sourceScene + "`n")
    Assert-Rejection 'stale preview after document bytes change' { Invoke-Be $applyArgs } 'preview is stale'
    Assert-True (!(Test-Path "$p3/assets/art") -and (Get-Digest $mainScene) -cne $sceneHash) 'Stale preview touched the project'
    Write-Utf8 $mainScene $sourceScene
    $modelPath="$p3/assets/models/orbit.glb"
    $sourceBytes=[IO.File]::ReadAllBytes($modelPath)
    [IO.File]::WriteAllBytes($modelPath,[byte[]]($sourceBytes + [byte]0))
    Assert-Rejection 'stale preview after asset bytes change' { Invoke-Be $applyArgs } 'preview is stale'
    Assert-True (!(Test-Path "$p3/assets/art") -and (Get-Digest "$p3/assets/models/orbit.glb.meta") -ceq $orbitMetaDigest) 'Stale asset preview moved its sidecar'
    [IO.File]::WriteAllBytes($modelPath,$sourceBytes)
    $move=Invoke-Be $applyArgs
    Assert-True ($move.applied -and $move.planSha256 -ceq $plan.planSha256 -and (Get-Digest "$p3/blackengine.project.json") -ceq $manifestHash) 'Guarded move changed project metadata'
    foreach($edit in $plan.documents){
        Assert-True ((Get-Digest "$p3/$($edit.resultFile)") -ceq $edit.afterSha256) 'Applied document bytes differ from preview'
    }
    Assert-True ($move.guid -ceq $orbit.guid -and $move.from -ceq 'assets/models/orbit.glb' -and $move.to -ceq 'assets/art/characters/orbit.glb') 'Move identity changed'
    Assert-True ($move.references -eq 9 -and $move.files -eq 2) "Wrong move rewrite counts: $($move|ConvertTo-Json -Compress)"
    Assert-True (!(Test-Path "$p3/assets/models/orbit.glb") -and !(Test-Path "$p3/assets/models/orbit.glb.meta")) 'Old model files remain'
    Assert-True ((Get-Digest "$p3/assets/art/characters/orbit.glb.meta") -ceq $orbitMetaDigest) 'Metadata changed during move'
    Assert-True ((Get-Content "$p3/assets/main.scene" -Raw).Contains('"mesh":"art/characters/orbit.glb"')) 'Scene mesh path was not rewritten'
    Assert-True ((Get-Content "$p3/assets/items.catalog.json" -Raw).Contains('"file":"art/characters/orbit.glb"')) 'Catalog path was not rewritten'
    Assert-True ((Invoke-Be @('asset','resolve',$p3,$orbit.guid)).path -ceq 'assets/art/characters/orbit.glb') 'GUID resolve after move failed'
    $verify2=Invoke-Be @('asset','verify',$p3)
    Assert-True ($verify2.references -eq 27) 'References changed after move'
    $movedRefs=Invoke-Be @('asset','refs',$p3,$orbit.guid)
    Assert-True ($movedRefs.count -eq 9) 'Refs by GUID lost after move'

    # Rename same-directory graph dependency, layers source, audio, and manifest preview.
    $warmGuid=(Invoke-Be @('asset','resolve',$p3,'assets/warm.layers.json')).guid
    $rename=Invoke-Be @('asset','rename',$p3,'assets/warm.layers.json','material.layers.json')
    Assert-True ($rename.guid -ceq $warmGuid -and $rename.references -eq 1 -and $rename.files -eq 1) 'Layer graph rename counts'
    Assert-True ((Get-Content "$p3/assets/game.graph.json" -Raw).Contains('"texture":"material.layers.json"')) 'Graph texture path not rewritten'
    $tex=Invoke-Be @('asset','rename',$p3,'assets/player.texture.json','base.texture.json')
    Assert-True ($tex.references -eq 1 -and $tex.files -eq 1) 'Layer source rename counts'
    Assert-True ((Get-Content "$p3/assets/material.layers.json" -Raw).Contains('"source":"base.texture.json"')) 'Layers source not rewritten'
    $audio=Invoke-Be @('asset','move',$p3,'assets/player.audio.json','assets/audio/player.audio.json')
    Assert-True ($audio.references -eq 1 -and $audio.files -eq 1) 'Audio move counts'
    Assert-True ((Get-Content "$p3/assets/game.graph.json" -Raw).Contains('"audio":"audio/player.audio.json"')) 'Graph audio path not rewritten'
    $preview=Invoke-Be @('asset','move',$p3,'assets/preview.png','assets/ui/preview.png')
    Assert-True ($preview.references -eq 1 -and $preview.files -eq 1) 'Preview move counts'
    Assert-True ((Get-Content "$p3/blackengine.project.json" -Raw).Contains('"preview": "assets/ui/preview.png"')) 'Manifest preview not rewritten'
    $null=Invoke-Be @('asset','verify',$p3)

    # Rename a scene referenced by a graph without touching its relative mesh paths.
    $nightGuid=(Invoke-Be @('asset','resolve',$p3,'assets/night.scene.json')).guid
    $night=Invoke-Be @('asset','rename',$p3,'assets/night.scene.json','dusk.scene.json')
    Assert-True ($night.guid -ceq $nightGuid -and $night.references -eq 1 -and $night.files -eq 1) 'Scene rename counts'
    Assert-True ((Get-Content "$p3/assets/game.graph.json" -Raw).Contains('"scene":"dusk.scene.json"')) 'Graph scene path not rewritten'
    $null=Invoke-Be @('asset','verify',$p3)
    $null=& "$PSScriptRoot/read-graph.ps1" -Graph "$p3/assets/game.graph.json" -AssetGroup main
    $null=& "$PSScriptRoot/project-graph.ps1" -Project $p3

    # Pin graph references to GUIDs: manual moves keep resolving without editing the graph.
    $pinned=Invoke-Be @('asset','pin',$p3)
    Assert-True ($pinned.references -eq 23 -and $pinned.files -eq 5) "Pin counts: $($pinned|ConvertTo-Json -Compress)"
    Assert-True ((Get-Content "$p3/assets/game.graph.json" -Raw).Contains('"texture":"guid:')) 'Graph was not pinned to GUID references'
    Assert-True ((Get-Content "$p3/assets/material.layers.json" -Raw).Contains('"source":"guid:')) 'Layers were not pinned to GUID references'
    Assert-True ((Get-Content "$p3/assets/items.catalog.json" -Raw).Contains('"file":"guid:')) 'Catalog was not pinned to GUID references'
    $null=Invoke-Be @('asset','verify',$p3)
    $sceneModels=& "$PSScriptRoot/read-scene.ps1" -Scene "$p3/assets/main.scene" -InspectModels | ConvertFrom-Json
    Assert-True (@($sceneModels | Where-Object { $_.mesh -ceq 'art/characters/orbit.glb' }).Count -eq 8) 'Pinned scene mesh did not resolve'
    [IO.File]::Move("$p3/assets/art/characters/orbit.glb","$p3/assets/art/characters/orbit-moved.glb")
    [IO.File]::Move("$p3/assets/art/characters/orbit.glb.meta","$p3/assets/art/characters/orbit-moved.glb.meta")
    $null=Invoke-Be @('asset','verify',$p3)
    $sceneModels=& "$PSScriptRoot/read-scene.ps1" -Scene "$p3/assets/main.scene" -InspectModels | ConvertFrom-Json
    Assert-True (@($sceneModels | Where-Object { $_.mesh -ceq 'art/characters/orbit-moved.glb' }).Count -eq 8) 'Pinned scene mesh did not follow manual move'
    $orbitMove=Invoke-Be @('asset','move',$p3,'assets/art/characters/orbit-moved.glb','assets/art/characters/orbit-final.glb')
    Assert-True ($orbitMove.references -eq 0 -and $orbitMove.files -eq 0) 'Pinned scene move rewrote a GUID mesh'
    $sceneModels=& "$PSScriptRoot/read-scene.ps1" -Scene "$p3/assets/main.scene" -InspectModels | ConvertFrom-Json
    Assert-True (@($sceneModels | Where-Object { $_.mesh -ceq 'art/characters/orbit-final.glb' }).Count -eq 8) 'Pinned scene mesh did not follow tool move'
    $null=Invoke-Be @('asset','verify',$p3)
    $stoneGuid=(Invoke-Be @('asset','resolve',$p3,'assets/stone.texture.json')).guid
    [IO.File]::Move("$p3/assets/stone.texture.json","$p3/assets/stone-moved.texture.json")
    [IO.File]::Move("$p3/assets/stone.texture.json.meta","$p3/assets/stone-moved.texture.json.meta")
    $null=Invoke-Be @('asset','verify',$p3)
    $stoneRefs=Invoke-Be @('asset','refs',$p3,$stoneGuid)
    Assert-True ($stoneRefs.count -eq 1 -and $stoneRefs.references[0].target -ceq 'assets/stone-moved.texture.json' -and $stoneRefs.references[0].value -ceq ('guid:' + $stoneGuid)) 'Layers GUID ref did not follow manual move'
    $stoneMove=Invoke-Be @('asset','move',$p3,'assets/stone-moved.texture.json','assets/art/stone.texture.json')
    Assert-True ($stoneMove.references -eq 0 -and $stoneMove.files -eq 0) 'Pinned layer move rewrote the layer source'
    $null=Invoke-Be @('asset','verify',$p3)
    $stoneRefs=Invoke-Be @('asset','refs',$p3,$stoneGuid)
    Assert-True ($stoneRefs.references[0].target -ceq 'assets/art/stone.texture.json') 'Layers GUID ref did not follow tool move'
    $deps=@()
    $null=& "$PSScriptRoot/cook-texture.ps1" -Texture "$p3/assets/material.layers.json" -OutFile "$work/layers.betex" -Dependencies ([ref]$deps) -Cache "$work/texture-cache"
    Assert-True ((Test-Path -LiteralPath "$work/layers.betex") -and $deps.Count -gt 0) 'GUID layer sources did not cook'
    $plan=& "$PSScriptRoot/read-graph.ps1" -Graph "$p3/assets/game.graph.json" -AssetGroup main
    Assert-True ($plan.Selected.audio.Replace('\','/').EndsWith('assets/audio/player.audio.json')) 'Pinned graph did not resolve audio'
    [IO.File]::Move("$p3/assets/audio/player.audio.json","$p3/assets/audio/renamed.audio.json")
    [IO.File]::Move("$p3/assets/audio/player.audio.json.meta","$p3/assets/audio/renamed.audio.json.meta")
    $null=Invoke-Be @('asset','verify',$p3)
    $plan=& "$PSScriptRoot/read-graph.ps1" -Graph "$p3/assets/game.graph.json" -AssetGroup main
    Assert-True ($plan.Selected.audio.Replace('\','/').EndsWith('assets/audio/renamed.audio.json')) 'Pinned graph broke after manual move'
    $guidMove=Invoke-Be @('asset','move',$p3,'assets/audio/renamed.audio.json','assets/sfx/final.audio.json')
    Assert-True ($guidMove.references -eq 0 -and $guidMove.files -eq 0) "Pinned asset move unexpectedly rewrote paths: $($guidMove|ConvertTo-Json -Compress)"
    $null=Invoke-Be @('asset','verify',$p3)
    $plan=& "$PSScriptRoot/read-graph.ps1" -Graph "$p3/assets/game.graph.json" -AssetGroup main
    Assert-True ($plan.Selected.audio.Replace('\','/').EndsWith('assets/sfx/final.audio.json')) 'Pinned graph did not follow asset move'

    # Mini project: document rebase, case-only rename, GUID pinning and negative rules.
    $mini="$work/mini"
    New-MiniProject $mini
    $miniEnsure=Invoke-Be @('asset','ensure',$mini)
    Assert-True ($miniEnsure.assets -eq 9 -and $miniEnsure.created -eq 9) "Mini ensure counts: $($miniEnsure|ConvertTo-Json -Compress)"
    $miniVerify=Invoke-Be @('asset','verify',$mini)
    Assert-True ($miniVerify.references -eq 11) "Mini references: $($miniVerify.references)"
    $allMiniRefs=Invoke-Be @('asset','refs',$mini)
    Assert-True ($allMiniRefs.count -eq 11 -and @($allMiniRefs.references).Count -eq 11) 'Unfiltered refs count differs'
    Assert-Rejection 'unknownGuid' { Invoke-Be @('asset','resolve',$mini,'11111111111141118111111111111111') } 'Unknown asset GUID'
    Assert-Rejection 'unknownAsset' { Invoke-Be @('asset','resolve',$mini,'assets/nope.png') } 'Asset not found'
    $partGuid=(Invoke-Be @('asset','resolve',$mini,'assets/models/part.glb')).guid
    $catMove=Invoke-Be @('asset','move',$mini,'assets/items.catalog.json','assets/models/items.catalog.json')
    Assert-True ($catMove.references -eq 1 -and $catMove.files -eq 1) 'Catalog self-reference was not rebased'
    Assert-True ((Get-Content "$mini/assets/models/items.catalog.json" -Raw).Contains('"file":"part.glb"')) 'Catalog file path not rebased'
    $null=Invoke-Be @('asset','verify',$mini)
    $caseMove=Invoke-Be @('asset','rename',$mini,'assets/models/part.glb','PART.glb')
    Assert-True ($caseMove.guid -ceq $partGuid -and $caseMove.references -eq 2 -and $caseMove.files -eq 2) "Case-only rename counts: $($caseMove|ConvertTo-Json -Compress)"
    Assert-True ((Get-Content "$mini/assets/main.scene" -Raw).Contains('"mesh":"models/PART.glb"')) 'Case-only scene mesh not rewritten'
    Assert-True ((Get-Content "$mini/assets/models/items.catalog.json" -Raw).Contains('"file":"PART.glb"')) 'Case-only catalog file not rewritten'
    $names=@([IO.Directory]::GetFiles("$mini/assets/models") | ForEach-Object { [IO.Path]::GetFileName($_) })
    Assert-True ($names -ccontains 'PART.glb' -and $names -ccontains 'PART.glb.meta') 'Filesystem case was not updated'
    $null=Invoke-Be @('asset','verify',$mini)

    # Selective pin converts one graph leaf and survives manual move plus tool move.
    $pixelGuid=(Invoke-Be @('asset','resolve',$mini,'assets/pixel.png')).guid
    $pinOne=Invoke-Be @('asset','pin',$mini,'assets/pixel.png')
    Assert-True ($pinOne.references -eq 1 -and $pinOne.files -eq 1) 'Selective pin counts'
    Assert-True ((Get-Content "$mini/assets/game.graph.json" -Raw).Contains('"texture":"guid:' + $pixelGuid + '"')) 'Selective pin did not rewrite the graph leaf'
    $null=Invoke-Be @('asset','verify',$mini)
    $plan=& "$PSScriptRoot/read-graph.ps1" -Graph "$mini/assets/game.graph.json" -AssetGroup pixel
    Assert-True ($plan.Selected.texture.Replace('\','/').EndsWith('assets/pixel.png')) 'Pinned mini texture did not resolve'
    [IO.File]::Move("$mini/assets/pixel.png","$mini/assets/pixel-moved.png")
    [IO.File]::Move("$mini/assets/pixel.png.meta","$mini/assets/pixel-moved.png.meta")
    $null=Invoke-Be @('asset','verify',$mini)
    $plan=& "$PSScriptRoot/read-graph.ps1" -Graph "$mini/assets/game.graph.json" -AssetGroup pixel
    Assert-True ($plan.Selected.texture.Replace('\','/').EndsWith('assets/pixel-moved.png')) 'Pinned mini texture broke after manual move'
    $pixelRefs=Invoke-Be @('asset','refs',$mini,$pixelGuid)
    Assert-True ($pixelRefs.count -eq 1 -and $pixelRefs.references[0].target -ceq 'assets/pixel-moved.png' -and $pixelRefs.references[0].value -ceq ('guid:' + $pixelGuid)) 'Refs did not follow pinned GUID target'
    $pixelMove=Invoke-Be @('asset','move',$mini,'assets/pixel-moved.png','assets/art/pixel.png')
    Assert-True ($pixelMove.references -eq 0 -and $pixelMove.files -eq 0) 'Pinned asset move rewrote a GUID leaf'
    $null=Invoke-Be @('asset','verify',$mini)
    $plan=& "$PSScriptRoot/read-graph.ps1" -Graph "$mini/assets/game.graph.json" -AssetGroup pixel
    Assert-True ($plan.Selected.texture.Replace('\','/').EndsWith('assets/art/pixel.png')) 'Pinned mini texture did not follow move'

    # Rejections on isolated copies.
    $bad="$work/bad-duplicate"
    Copy-Project $mini $bad
    $m1=Get-Content "$bad/assets/main.scene.meta" -Raw
    $other=(Get-ChildItem "$bad/assets" -Filter *.meta | Where-Object { $_.Name -cne 'main.scene.meta' } | Select-Object -First 1)
    $saved=Get-Content $other.FullName -Raw
    Write-Utf8 $other.FullName $m1
    Assert-Rejection 'duplicateGuid' { Invoke-Be @('asset','verify',$bad) } 'Duplicate asset GUID'
    Write-Utf8 $other.FullName $saved

    $bad="$work/bad-missing"
    Copy-Project $mini $bad
    Remove-Item -LiteralPath "$bad/assets/preview.png.meta"
    Assert-Rejection 'missingMeta' { Invoke-Be @('asset','verify',$bad) } 'Missing asset metadata'
    $repair=Invoke-Be @('asset','ensure',$bad)
    Assert-True ($repair.created -eq 1 -and $repair.existing -eq 8) 'Ensure did not repair one missing sidecar'

    $bad="$work/bad-orphan"
    Copy-Project $mini $bad
    Remove-Item -LiteralPath "$bad/assets/preview.png"
    Assert-Rejection 'orphanMeta' { Invoke-Be @('asset','verify',$bad) } 'Orphan asset metadata'
    Assert-Rejection 'orphanEnsure' { Invoke-Be @('asset','ensure',$bad) } 'Orphan asset metadata'

    $bad="$work/bad-format"
    Copy-Project $mini $bad
    Write-Utf8 "$bad/assets/main.scene.meta" '{"format":"be.asset/1","guid":"00000000000000000000000000000000"}'
    Assert-Rejection 'invalidGuid' { Invoke-Be @('asset','verify',$bad) } 'Invalid asset metadata'
    Write-Utf8 "$bad/assets/main.scene.meta" '{"format":"be.asset/2","guid":"11111111111141118111111111111111"}'
    Assert-Rejection 'invalidMetaFormat' { Invoke-Be @('asset','verify',$bad) } 'Invalid asset metadata'

    $bad="$work/bad-wrongcase"
    Copy-Project $mini $bad
    Write-Utf8 "$bad/assets/main.scene" '{"format":"be.scene/1","nodes":[{"id":0,"name":"part","mesh":"Models/PART.glb","rgb":"FFFFFF"}]}'
    Assert-Rejection 'wrongCaseRef' { Invoke-Be @('asset','verify',$bad) } 'Missing or wrong-case'

    $bad="$work/bad-missingref"
    Copy-Project $mini $bad
    Write-Utf8 "$bad/assets/main.scene" '{"format":"be.scene/1","nodes":[{"id":0,"name":"part","mesh":"models/missing.glb","rgb":"FFFFFF"}]}'
    Assert-Rejection 'missingRef' { Invoke-Be @('asset','verify',$bad) } 'Missing or wrong-case'

    $bad="$work/bad-json"
    Copy-Project $mini $bad
    Write-Utf8 "$bad/assets/game.graph.json" '{"format":"blackengine.graph/1",'
    Assert-Rejection 'malformedGraph' { Invoke-Be @('asset','verify',$bad) } 'Invalid JSON document'

    $bad="$work/bad-guidref"
    Copy-Project $mini $bad
    $graphFile="$bad/assets/game.graph.json"
    $graphText=Get-Content $graphFile -Raw
    Write-Utf8 $graphFile ($graphText.Replace('guid:' + $pixelGuid,'guid:11111111111141118111111111111111'))
    Assert-Rejection 'unknownGuidRef' { Invoke-Be @('asset','verify',$bad) } 'Unknown asset GUID reference'
    Assert-Rejection 'unknownGuidReadGraph' { & "$PSScriptRoot/read-graph.ps1" -Graph $graphFile -AssetGroup pixel } 'Unknown asset GUID'
    Write-Utf8 $graphFile ($graphText.Replace('guid:' + $pixelGuid,'guid:not-a-guid'))
    Assert-Rejection 'malformedGuidRef' { Invoke-Be @('asset','verify',$bad) } 'Invalid asset reference'
    Assert-Rejection 'malformedGuidReadGraph' { & "$PSScriptRoot/read-graph.ps1" -Graph $graphFile -AssetGroup pixel } 'Invalid GUID source'

    $bad="$work/bad-layerguid"
    Copy-Project $mini $bad
    $layersFile="$bad/assets/part.layers.json"
    $layersText=Get-Content $layersFile -Raw
    Write-Utf8 $layersFile ($layersText.Replace('base.texture.json','guid:33333333333343338333333333333333'))
    Assert-Rejection 'unknownLayerGuidRef' { Invoke-Be @('asset','verify',$bad) } 'Unknown asset GUID reference'
    Write-Utf8 $layersFile ($layersText.Replace('base.texture.json','guid:bad'))
    Assert-Rejection 'malformedLayerGuidRef' { Invoke-Be @('asset','verify',$bad) } 'Invalid asset reference'

    $bad="$work/bad-catalogguid"
    Copy-Project $mini $bad
    $catalogFile="$bad/assets/models/items.catalog.json"
    $catalogText=Get-Content $catalogFile -Raw
    Write-Utf8 $catalogFile ($catalogText.Replace('PART.glb','guid:33333333333343338333333333333333'))
    Assert-Rejection 'unknownCatalogGuidRef' { Invoke-Be @('asset','verify',$bad) } 'Unknown asset GUID reference'
    Write-Utf8 $catalogFile ($catalogText.Replace('PART.glb','guid:bad'))
    Assert-Rejection 'malformedCatalogGuidRef' { Invoke-Be @('asset','verify',$bad) } 'Invalid asset reference'

    # Refactor preflight rejections leave the project unchanged.
    Assert-Rejection 'traversalSource' { Invoke-Be @('asset','move',$mini,'assets/../assets/models/part.glb','assets/x.glb') } 'Unsafe path|under assets'
    Assert-Rejection 'escapeDestination' { Invoke-Be @('asset','move',$mini,'assets/models/PART.glb','assets/../part.glb') } 'Unsafe path|under assets'
    Assert-Rejection 'metadataDestination' { Invoke-Be @('asset','move',$mini,'assets/models/PART.glb','assets/other.glb.meta') } 'metadata|Unsafe'
    Assert-Rejection 'destinationExists' { Invoke-Be @('asset','move',$mini,'assets/models/PART.glb','assets/base.texture.json') } 'Destination already exists'
    Assert-Rejection 'samePath' { Invoke-Be @('asset','rename',$mini,'assets/models/PART.glb','PART.glb') } 'identical'
    Assert-Rejection 'fixedScene' { Invoke-Be @('asset','rename',$mini,'assets/main.scene','world.scene') } 'manifest fixes'
    Assert-Rejection 'fixedGraph' { Invoke-Be @('asset','rename',$mini,'assets/game.graph.json','other.graph.json') } 'manifest fixes'
    $before=(Get-Content "$mini/assets/part.layers.json" -Raw)
    Assert-Rejection 'layerPathViolation' { Invoke-Be @('asset','move',$mini,'assets/part.layers.json','assets/sub/part.layers.json') } 'invalid layers path'
    Assert-True ((Get-Content "$mini/assets/part.layers.json" -Raw) -ceq $before -and (Test-Path "$mini/assets/part.layers.json")) 'Failed refactor modified the project'
    $null=Invoke-Be @('asset','verify',$mini)
    & pwsh -NoProfile -File "$PSScriptRoot/read-graph.ps1" "$mini/assets/game.graph.json" -Inspect | Out-Null

    # A write failure after the move must roll the move back and keep metadata.
    $locked="$work/locked"
    Copy-Project $mini $locked
    $baseGuid=(Invoke-Be @('asset','resolve',$locked,'assets/base.texture.json')).guid
    $baseMetaDigest=Get-Digest "$locked/assets/base.texture.json.meta"
    $lease=[IO.File]::Open("$locked/assets/part.layers.json",[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
    try {
        Assert-Rejection 'rollbackOnLockedDocument' { Invoke-Be @('asset','rename',$locked,'assets/base.texture.json','renamed.texture.json') } '.+'
    } finally { $lease.Dispose() }
    Assert-True ((Test-Path "$locked/assets/base.texture.json") -and !(Test-Path "$locked/assets/renamed.texture.json")) 'Failed write left the asset moved'
    Assert-True ((Get-Digest "$locked/assets/base.texture.json.meta") -ceq $baseMetaDigest) 'Failed write changed metadata'
    Assert-True ((Invoke-Be @('asset','resolve',$locked,$baseGuid)).path -ceq 'assets/base.texture.json') 'GUID identity changed after rollback'
    $null=Invoke-Be @('asset','verify',$locked)

    # A failure after one document was written must restore that document too.
    $locked2="$work/locked2"
    Copy-Project $mini $locked2
    $catalogBefore=Get-Content "$locked2/assets/models/items.catalog.json" -Raw
    $sceneBytes=[IO.File]::ReadAllBytes("$locked2/assets/main.scene")
    $partGuid2=(Invoke-Be @('asset','resolve',$locked2,'assets/models/PART.glb')).guid
    $lease2=[IO.File]::Open("$locked2/assets/main.scene",[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
    try {
        Assert-Rejection 'rollbackWrittenDocument' { Invoke-Be @('asset','rename',$locked2,'assets/models/PART.glb','RENAMED.glb') } '.+'
    } finally { $lease2.Dispose() }
    Assert-True ((Test-Path "$locked2/assets/models/PART.glb") -and !(Test-Path "$locked2/assets/models/RENAMED.glb")) 'Failed second write left the asset renamed'
    Assert-True ((Get-Content "$locked2/assets/models/items.catalog.json" -Raw) -ceq $catalogBefore) 'Written catalog document was not rolled back'
    Assert-True ([Linq.Enumerable]::SequenceEqual([IO.File]::ReadAllBytes("$locked2/assets/main.scene"),$sceneBytes)) 'Scene changed during failed refactor'
    Assert-True ((Invoke-Be @('asset','resolve',$locked2,$partGuid2)).path -ceq 'assets/models/PART.glb') 'Model GUID changed after second rollback'
    $null=Invoke-Be @('asset','verify',$locked2)

    # Rollback also removes directories created by the failed refactor.
    $locked3="$work/locked3"
    Copy-Project $mini $locked3
    $lease3=[IO.File]::Open("$locked3/assets/part.layers.json",[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
    try {
        Assert-Rejection 'rollbackCreatedDirectory' { Invoke-Be @('asset','move',$locked3,'assets/base.texture.json','assets/newdir/base2.texture.json') } '.+'
    } finally { $lease3.Dispose() }
    Assert-True ((Test-Path "$locked3/assets/base.texture.json") -and !(Test-Path "$locked3/assets/newdir")) 'Failed move left a file or directory behind'
    $null=Invoke-Be @('asset','verify',$locked3)

    # Scene and catalog GUID refs are pinned and survive manual and tool moves.
    $scenePin=Invoke-Be @('asset','pin',$mini,'assets/models/PART.glb')
    Assert-True ($scenePin.references -eq 2 -and $scenePin.files -eq 2) "Scene pin counts: $($scenePin|ConvertTo-Json -Compress)"
    Assert-True ((Get-Content "$mini/assets/main.scene" -Raw).Contains('"mesh":"guid:')) 'Scene mesh was not pinned to GUID'
    Assert-True ((Get-Content "$mini/assets/models/items.catalog.json" -Raw).Contains('"file":"guid:')) 'Catalog entry was not pinned to GUID'
    $null=Invoke-Be @('asset','verify',$mini)
    $sceneModels=& "$PSScriptRoot/read-scene.ps1" -Scene "$mini/assets/main.scene" -InspectModels | ConvertFrom-Json
    Assert-True (@($sceneModels).Count -eq 1 -and $sceneModels[0].mesh -ceq 'models/PART.glb') 'Pinned mini scene did not resolve'
    [IO.File]::Move("$mini/assets/models/PART.glb","$mini/assets/models/FINAL.glb")
    [IO.File]::Move("$mini/assets/models/PART.glb.meta","$mini/assets/models/FINAL.glb.meta")
    $null=Invoke-Be @('asset','verify',$mini)
    $sceneModels=& "$PSScriptRoot/read-scene.ps1" -Scene "$mini/assets/main.scene" -InspectModels | ConvertFrom-Json
    Assert-True ($sceneModels[0].mesh -ceq 'models/FINAL.glb') 'Pinned mini scene did not follow manual move'
    $modelMove=Invoke-Be @('asset','move',$mini,'assets/models/FINAL.glb','assets/art/FINAL.glb')
    Assert-True ($modelMove.references -eq 0 -and $modelMove.files -eq 0) 'Pinned mini model move rewrote a GUID mesh'
    $null=Invoke-Be @('asset','verify',$mini)
    $sceneModels=& "$PSScriptRoot/read-scene.ps1" -Scene "$mini/assets/main.scene" -InspectModels | ConvertFrom-Json
    Assert-True ($sceneModels[0].mesh -ceq 'art/FINAL.glb') 'Pinned mini scene did not follow tool move'
    $finalGuid=(Invoke-Be @('asset','resolve',$mini,'assets/art/FINAL.glb')).guid

    $bad="$work/bad-manifest-guid"
    Copy-Project $mini $bad
    $manifestFile="$bad/blackengine.project.json"
    $manifestText=Get-Content $manifestFile -Raw
    $sampleGuid='11111111111141118111111111111111'
    Write-Utf8 $manifestFile ($manifestText -replace '"scene"\s*:\s*"[^"]*"', ('"scene": "guid:'+$sampleGuid+'"'))
    Assert-Rejection 'manifestSceneGuid' { Invoke-Be @('asset','verify',$bad) } 'Manifest references must remain'
    Assert-Rejection 'manifestSceneGuidProject' { & "$PSScriptRoot/project-graph.ps1" -Project $bad } 'Invalid project startup scene'
    Write-Utf8 $manifestFile ($manifestText -replace '"graph"\s*:\s*"[^"]*"', ('"graph": "guid:'+$sampleGuid+'"'))
    Assert-Rejection 'manifestGraphGuid' { Invoke-Be @('asset','verify',$bad) } 'Manifest references must remain'
    Assert-Rejection 'manifestGraphGuidProject' { & "$PSScriptRoot/project-graph.ps1" -Project $bad } 'Invalid project graph path|Invalid project'
    Write-Utf8 $manifestFile ($manifestText -replace '"preview"\s*:\s*"[^"]*"', ('"preview": "guid:'+$sampleGuid+'"'))
    Assert-Rejection 'manifestPreviewGuid' { Invoke-Be @('asset','verify',$bad) } 'Manifest references must remain'

    $bad="$work/bad-sceneguid"
    Copy-Project $mini $bad
    $sceneFile="$bad/assets/main.scene"
    $sceneText=Get-Content $sceneFile -Raw
    Write-Utf8 $sceneFile ($sceneText.Replace('guid:'+$finalGuid,'guid:33333333333343338333333333333333'))
    Assert-Rejection 'unknownSceneGuidRef' { Invoke-Be @('asset','verify',$bad) } 'Unknown asset GUID reference'
    Assert-Rejection 'unknownSceneGuidRead' { & "$PSScriptRoot/read-scene.ps1" -Scene $sceneFile } 'Unknown asset GUID'
    Write-Utf8 $sceneFile ($sceneText.Replace('guid:'+$finalGuid,'guid:bad'))
    Assert-Rejection 'malformedSceneGuidRef' { Invoke-Be @('asset','verify',$bad) } 'Invalid asset reference'
    Assert-Rejection 'malformedSceneGuidRead' { & "$PSScriptRoot/read-scene.ps1" -Scene $sceneFile } 'Invalid GUID source'

    [ordered]@{asset='ok';templateAssets=$assetCount;templateRefs=$verify.references;miniRefs=$miniVerify.references;
        rejections=$rejections.Count;elapsedMs=$time.ElapsedMilliseconds}|ConvertTo-Json -Compress
} finally { Close-BeRunCache $run }
