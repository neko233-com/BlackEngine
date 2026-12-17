#requires -Version 7.7
# Both CLI routes and the optional PNG preview guard their native build and
# renderer. Keep the artifacts in an outer lease until every check succeeds.
param([string]$TraceDir)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
. "$root/scripts/guard.ps1"
$be=Join-Path $PSScriptRoot 'be.ps1'
$fixture=Join-Path $root 'examples/preview/Signal.canvas'

function Get-FreshCanvasTrace([string]$Name){
    if(!$Name -or $Name -match '^[\\/]' -or $Name -match '^[a-z]:($|[^\\/])' -or
       ($Name -replace '^[a-z]:[\\/]','') -match '[:<>"|?*\x00-\x1f]'){
        throw 'TraceDir requires a new local directory'
    }
    $path=[IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetFullPath($Name,$PWD.Path))
    if($path -notmatch '^[a-z]:\\[^:]+$' -or $path -match '[ .]$' -or
        [IO.DriveInfo]::new([IO.Path]::GetPathRoot($path)).DriveType -eq 'Network'){
        throw 'TraceDir requires a local drive'
    }
    $base=[IO.Path]::GetPathRoot($path)
    foreach($part in [IO.Path]::GetDirectoryName($path).Substring($base.Length).Split('\')){
        if(!$part){continue}
        $base=[IO.Path]::Combine($base,$part)
        $dir=[IO.DirectoryInfo]::new($base)
        if(!$dir.Exists -or $dir.Attributes.HasFlag([IO.FileAttributes]::ReparsePoint)){
            throw 'TraceDir parent must exist without links'
        }
    }
    if([IO.Path]::Exists($path)){throw 'TraceDir already exists'}
    return $path
}

$trace=if($PSBoundParameters.ContainsKey('TraceDir')){Get-FreshCanvasTrace $TraceDir}
$fixtureHash=(Get-FileHash -LiteralPath $fixture -Algorithm SHA256).Hash
$lease=New-BeRunCache
try{
    # The camera's default probe is at (384,216). Rewind without rebuilding
    # the document, then test an empty region of the panel and the background.
    $seek=@('tick=0','capture','tick=17','capture','tick=0','capture')
    $commands=$seek+@('probe=384,100','capture','probe=0,0','capture')
    $lines=@(& $be cui canvas $fixture @commands)
    if($lines.Count -ne 5){throw "Expected five canvas records, got $($lines.Count)"}
    $frames=@($lines | ForEach-Object {ConvertFrom-Json -InputObject $_ -AsHashtable -DateKind String})
    $ticks=0,17,0,0,0
    for($i=0;$i -lt $frames.Count;$i++){
        $frame=$frames[$i]
        if($frame.tick -ne $ticks[$i] -or $frame.particles -ne 127 -or $frame.pixels -le 0 -or
           $frame.hash -isnot [string] -or $frame.hash -cnotmatch '^-?\d+$'){
            throw "Invalid particle sample at capture $i"
        }
        if($i -lt 3){
            if($frame.surface -ne 1 -or $frame.targetUid -ne 7001 -or $frame.target -lt 0 -or
               $frame.target -ne $frames[0].target -or $frame.localX -lt 165 -or $frame.localX -ge 345 -or
               $frame.localY -lt 98 -or $frame.localY -ge 126){
                throw "Launch button binding missing at capture $i"
            }
        }else{
            if($frame.targetUid -ne 0 -or $frame.target -ne -1 -or $frame.hash -cne $frames[0].hash){
                throw 'A probe move changed the frame or retained a stale binding'
            }
        }
    }
    if($frames[3].surface -ne 1 -or $frames[4].surface -ne -1 -or
       $frames[0].hash -ceq $frames[1].hash -or $frames[0].hash -cne $frames[2].hash){
        throw 'Expected a moving, reversible canvas and distinct on/off-surface misses'
    }

    $png=Join-Path $lease.FullName 'signal-gpu-17.png'
    $result=@(& $be cui canvas-gpu $fixture $png 'tick=17' verify)
    if($LASTEXITCODE -ne 0 -or $result.Count -ne 1){throw "Hardware verification failed. $result"}
    $gpu=ConvertFrom-Json -InputObject $result[0] -AsHashtable -DateKind String -Depth 12
    $a=$gpu.asset
    if(!$gpu.ok -or $gpu.schema -cne 'blackengine.canvas-gl-check/1' -or $gpu.png -cne $png -or
       $a.source -cne $fixture -or $a.width -ne 384 -or $a.height -ne 216 -or $a.pixels -ne 82944 -or
       $a.tick -ne 17 -or $a.emitters -ne 5 -or $a.particles -ne $frames[1].particles -or
       $a.buttons -ne 1 -or $a.draw_calls -ne 5 -or $a.quads -le $a.particles -or
       !$a.renderer -or !$a.closed -or $a.frames -ne 1 -or $a.uploads -ne 1 -or $a.readbacks -ne 1 -or
       $a.mismatch_pixels -ne 0 -or $a.max_channel_error -ne 0 -or $a.cpu_hash -ne $a.frame_hash -or
       !$gpu.synthetic.closed -or $gpu.synthetic.layers.Count -ne 3 -or $gpu.synthetic.ascii_glyphs -ne 95){
        throw "Invalid Signal hardware result. $result"
    }
    $pngHash=(Get-FileHash -LiteralPath $png -Algorithm SHA256).Hash
    if($trace){
        # CUI hashes describe the projected stage. The GPU compares its
        # unprojected texture to the CPU internally. Keep both views distinct.
        $preview=Join-Path $root 'scripts/preview.ps1'
        $captures=@(& $preview -Mode canvas -Model $fixture -Commands $seek -JsonLines -ReportLease $lease)
        if($captures.Count -ne 3){throw 'Missing software comparison frames'}
        $images=@()
        for($i=0;$i -lt 3;$i++){
            $shot=ConvertFrom-Json -InputObject $captures[$i] -AsHashtable -DateKind String
            foreach($key in 'hash','target','targetUid','tick','particles','localX','localY','surface','pixels'){
                if($shot[$key] -cne $frames[$i][$key]){throw "Image differs from CUI at $i for $key"}
            }
            if($shot.sourceSha256 -ne $fixtureHash -or $shot.width -ne 768 -or $shot.height -ne 432 -or
               !$shot.path.StartsWith($lease.FullName+'\',[StringComparison]::OrdinalIgnoreCase)){
                throw "Invalid frame provenance at capture $i"
            }
            $images+=$shot.path
        }
        $hashes=@($images | ForEach-Object {(Get-FileHash -LiteralPath $_ -Algorithm SHA256).Hash})
        if($hashes[0] -cne $hashes[2] -or $hashes[0] -ceq $hashes[1]){throw 'PNG rewind mismatch'}
        if((Get-FileHash -LiteralPath $fixture -Algorithm SHA256).Hash -cne $fixtureHash){throw 'Signal source changed'}
        $trace=Get-FreshCanvasTrace $trace
        $dir=New-Item -ItemType Directory -Path $trace -ErrorAction Stop
        if($dir.Attributes.HasFlag([IO.FileAttributes]::ReparsePoint)){throw 'Refusing a linked trace directory'}
        $names='signal-stage-0.png','signal-stage-17.png','signal-stage-rewind.png'
        for($i=0;$i -lt 3;$i++){[IO.File]::Copy($images[$i],(Join-Path $trace $names[$i]),$false)}
        $gpu.png=[IO.Path]::GetFileName($png)
        [IO.File]::Copy($png,(Join-Path $trace $gpu.png),$false)
        $record=[ordered]@{
            schema='blackengine.canvas-bindings/1';ok=$true;sourceSha256=$fixtureHash
            frames=$frames;stageFiles=$names;stageSha256=$hashes;gpu=$gpu;gpuSha256=$pngHash
        }
        $json=ConvertTo-Json -InputObject $record -Depth 14
        $stream=[IO.File]::Open((Join-Path $trace 'report.json'),'CreateNew','Write','None')
        try{$stream.Write([Text.Encoding]::UTF8.GetBytes($json))}finally{$stream.Dispose()}
    }
    "PASS Signal UID 7001 ticks 0/17/0 particles 127 draws 5 RGB mismatches 0 renderer $($a.renderer)"
}finally{Close-BeRunCache $lease}
