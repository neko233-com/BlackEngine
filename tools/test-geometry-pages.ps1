#requires -Version 7.7
# Run the unmodified import/cook path, including the automatic BE2 -> BEM3 transition.
$ErrorActionPreference='Stop'
. "$PSScriptRoot/wang.ps1"
$run=New-BeRunCache
try {
    $dir=$run.FullName
    $assets="$PSScriptRoot/../assets"
    $doc=Get-Content "$assets/models.scene.json" -Raw | ConvertFrom-Json -AsHashtable
    $doc.Remove('behavior')
    $original=$doc.nodes[1]
    $doc.nodes=@(foreach ($i in 1..24) {
        $node=$original.Clone()
        $node.id=$i
        $node.name="orbit$i"
        $node.mesh='orbit.glb'
        $node
    })
    Copy-Item "$assets/models/orbit.glb" "$dir/orbit.glb"
    [IO.File]::WriteAllText("$dir/large.scene",($doc|ConvertTo-Json -Depth 12))
    & "$PSScriptRoot/cook-scene.ps1" -Scene "$dir/large.scene" -OutFile "$dir/page.bemesh"
    $bytes=[IO.File]::ReadAllBytes("$dir/page.bemesh")
    $total=24*2832
    $pages=[math]::Ceiling($total/2048)
    if ([Text.Encoding]::ASCII.GetString($bytes,0,4) -cne 'BEM3' -or
        [BitConverter]::ToInt32($bytes,12) -ne $pages -or [BitConverter]::ToInt32($bytes,16) -ne $total) {
        throw 'Imported mesh was truncated or not automatically paged'
    }
    $cursor=24+21*4
    for ($i=0;$i -lt $pages;$i++) {
        $size=[BitConverter]::ToInt32($bytes,$cursor)
        if ($size -ne [Math]::Min(2048,($total-2048*$i))) { throw "Wrong page length at $i" }
        $tail=$cursor
        $cursor+=4+132*$size
    }
    if ($cursor -ne $bytes.Length) { throw 'Trailing or missing mesh bytes' }
    & "$PSScriptRoot/update-player.ps1" -Scene -ValidatePayload $bytes
    [Array]::Clear($bytes,$tail,4)
    $rejected=$false
    try { & "$PSScriptRoot/update-player.ps1" -Scene -ValidatePayload $bytes } catch { $rejected=$true }
    if (!$rejected) { throw 'Empty tail page accepted' }
    "geometry-pages-ok triangles=$total pages=$pages tail=$size"
} finally { Close-BeRunCache $run }
