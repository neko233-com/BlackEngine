#requires -Version 7.5
# Headless coverage of the native renderer, JSON Lines and self-contained report.
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=Split-Path $PSScriptRoot
. "$root/scripts/guard.ps1"
$preview=Join-Path $root 'scripts/preview.ps1'
$fixture=Join-Path $root 'examples/preview/Station.canvas'
$digest=(Get-FileHash -LiteralPath $fixture).Hash
$lease=New-BeRunCache
try {
    # Exercise literal file paths and quoted replay commands without touching
    # the checked-in scene. The preview entry guards compilation and rendering.
    $path=Join-Path $lease.FullName "Station '01' & test.canvas"
    Copy-Item -LiteralPath $fixture -Destination $path
    $options=@{ Mode='canvas'; Model=$path; JsonLines=$true; ReportLease=$lease }
    $invalid=@('depth=1999','depth=12001','yaw=-76','yaw=76','yaw=1.5','opacity=-1','opacity=256',
        'cover=2','probe=-1,0','probe=768,0','probe=0,432','probe=1','probe=1,2,3','fov=60','ortho;capture')
    foreach($token in $invalid){
        try {
            & $preview @options -Commands @('capture',$token) | Out-Null
            throw "Canvas accepted an invalid command: $token"
        } catch {
            if($_.Exception.Message -cne "Invalid canvas preview token: $token"){throw}
        }
    }
    if(Test-Path -LiteralPath (Join-Path $lease.FullName 'build')){throw 'Invalid commands published a report'}

    $commands=@(
        'capture',
        'cover=1','capture',
        'cover=0','opacity=0','capture',
        'opacity=255','perspective','depth=5000','yaw=-30','probe=384,216','capture',
        'yaw=0','depth=12000','probe=767,431','capture',
        'ortho','depth=5000','probe=384,216','capture'
    )
    $rows=@(& $preview @options -Commands $commands -DataOnly)
    if($rows.Count -ne 6 -or (Test-Path -LiteralPath (Join-Path $lease.FullName 'build'))){
        throw 'Expected six data records without published files'
    }
    $lines=@(& $preview @options -Commands $commands)
    if($lines.Count -ne 6){throw "Expected six captures, got $($lines.Count)"}
    $frames=@($lines | ForEach-Object {ConvertFrom-Json -InputObject $_ -AsHashtable})
    for($i=0;$i -lt $frames.Count;$i++){
        $record=$rows[$i]|ConvertFrom-Json -AsHashtable
        if($record.Count -ne 6){throw 'Unexpected agent output fields'}
        foreach($field in 'hash','pixels','surface','target','localX','localY'){
            if($record[$field] -cne $frames[$i][$field]){throw "Agent and image differ at frame $i field $field"}
        }
    }
    $first,$blocked,$clear,$tilted,$edge,$restored=$frames
    if($first.projection -cne 'ortho' -or $first.depth -ne 5000 -or $first.yaw -ne 0 -or
        $first.opacity -ne 255 -or $first.cover -ne 0 -or $first.pixels -le 0 -or
        $first.probeX -ne 384 -or $first.probeY -ne 216 -or $first.surface -ne 1 -or
        $first.target -lt 0 -or $first.localX -lt 0 -or $first.localY -lt 0){
        throw 'Station center must hit a button on surface 1 under the default camera'
    }
    if($blocked.cover -ne 1 -or $blocked.opacity -ne 255 -or $blocked.hash -ceq $first.hash -or
        $blocked.triangles -le 0 -or $blocked.pixels -ge $first.pixels -or
        $clear.cover -ne 0 -or $clear.opacity -ne 0 -or $clear.pixels -ne 0 -or $clear.triangles -ne 0 -or
        $clear.hash -ceq $first.hash -or $clear.hash -ceq $blocked.hash){
        throw 'Occluding geometry and a fully transparent canvas must produce distinct images'
    }
    foreach($f in $blocked,$clear){
        if($f.probeX -ne 384 -or $f.probeY -ne 216 -or $f.surface -ne -1 -or $f.target -ne -1 -or
            $f.localX -ne -1 -or $f.localY -ne -1){throw 'Occluded or transparent probe retained a hit'}
    }
    if($tilted.projection -cne 'perspective' -or $tilted.yaw -ne -30 -or $tilted.depth -ne 5000 -or
        $tilted.opacity -ne 255 -or $tilted.hash -ceq $first.hash -or $tilted.pixels -le 0 -or
        $edge.projection -cne 'perspective' -or $edge.depth -ne 12000 -or $edge.probeX -ne 767 -or
        $edge.probeY -ne 431 -or $edge.surface -ne -1){throw 'Camera change or image-edge probe failed'}
    foreach($key in 'hash','projection','depth','yaw','opacity','cover','probeX','probeY','surface','target','localX','localY'){
        if($first[$key] -cne $restored[$key]){throw "Restoring the original camera changed $key"}
    }

    $relative=[IO.Path]::GetRelativePath($lease.FullName,$first.report).Replace('\','/')
    if($relative -cnotmatch '\Abuild/previews/[0-9a-f]{24}/report\.json\z'){throw 'Report escaped its test lease'}
    $folder=Split-Path -LiteralPath $first.report
    $json=[IO.File]::ReadAllText($first.report)
    $html=[IO.File]::ReadAllText((Join-Path $folder 'index.html'))
    $inline=[regex]::Match($html,'(?s)<script type="application/json" id="report">(.*?)</script>')
    if(!$inline.Success -or $inline.Groups[1].Value -cne $json -or $html.Contains('__BE_DATA__') -or
        !$html.Contains('id="probeInfo"') -or !$html.Contains('id="probeCommand"') -or
        $html -match '<script\b[^>]*\bsrc\s*='){throw 'Expected matching embedded offline canvas report'}
    $report=$json | ConvertFrom-Json -AsHashtable
    if($report.mode -cne 'canvas' -or $report.schema -cne 'blackengine.preview/1' -or
        $report.renderer -cne 'software' -or $report.sourceSha256 -ne $digest -or
        $report.frames.Count -ne $frames.Count){throw 'Report source or schema mismatch'}
    $replay=[Collections.Generic.List[string]]::new()
    $prefix="pwsh -NoProfile -File ./tools/be.ps1 preview canvas '"+$path.Replace("'","''")+"' "
    $pngHashes=@()
    for($i=0;$i -lt $frames.Count;$i++){
        $f=$frames[$i]
        if($f.mode -cne 'canvas' -or $f.renderer -cne 'software' -or $f.schema -cne $report.schema -or
            $f.sourceSha256 -ne $digest -or $f.report -cne $first.report -or $f.file -cne "frame-$i.png" -or
            $f.path -cne (Join-Path $folder $f.file) -or $f.width -ne 768 -or $f.height -ne 432 -or $f.time_ms -ne 500*$i -or
            $f.hash -isnot [string] -or $f.hash -cnotmatch '\A-?\d+\z' -or $f.pixels -lt 0 -or $f.triangles -lt 0){
            throw "Invalid canvas metadata for frame $i"
        }
        foreach($key in 'file','command','hash','time_ms','width','height','pixels','triangles','projection',
            'depth','yaw','opacity','cover','probeX','probeY','surface','target','localX','localY'){
            if(!$f.Contains($key) -or !$report.frames[$i].Contains($key) -or $f[$key] -cne $report.frames[$i][$key]){
                throw "Frame $i JSON Lines and report differ for $key"
            }
        }
        $png=[IO.File]::ReadAllBytes($f.path)
        if($png.Length -lt 48 -or [Convert]::ToHexString($png,0,8) -cne '89504E470D0A1A0A' -or
            [Convert]::ToHexString($png,16,8) -cne '00000300000001B0'){throw "Expected a 768x432 PNG at frame $i"}
        $pngHashes+=(Get-FileHash -LiteralPath $f.path).Hash
        # Recover only the allowlisted token vector. Never evaluate a command string.
        if(!$f.command.StartsWith($prefix,[StringComparison]::Ordinal)){throw "Incorrect command path at frame $i"}
        $tokens=$f.command.Substring($prefix.Length).Split(' ')
        $expected=@($f.projection,"depth=$($f.depth)","yaw=$($f.yaw)","opacity=$($f.opacity)",
            "cover=$($f.cover)","probe=$($f.probeX),$($f.probeY)",'capture')
        if($tokens.Count -ne $expected.Count -or $tokens[-1] -cne 'capture'){throw "Incomplete command at frame $i"}
        foreach($token in $expected){
            if($tokens -cnotcontains $token){throw "Missing $token at frame $i"}
        }
        $replay.AddRange($tokens)
    }
    if($pngHashes[0] -cne $pngHashes[-1] -or $pngHashes[0] -ceq $pngHashes[1] -or
        $pngHashes[0] -ceq $pngHashes[2]){throw 'Unexpected PNG content across state transitions'}
    $again=@(& $preview @options -Commands $replay.ToArray())
    if($again.Count -ne $lines.Count){throw 'Incomplete replay'}
    for($i=0;$i -lt $again.Count;$i++){
        $actual=$again[$i] | ConvertFrom-Json -AsHashtable
        if($again[$i] -cne $lines[$i] -or (Get-FileHash -LiteralPath $actual.path).Hash -cne $pngHashes[$i]){
            throw "Canvas replay differs at frame $i"
        }
    }
    if((Get-FileHash -LiteralPath $fixture).Hash -ne $digest -or (Get-FileHash -LiteralPath $path).Hash -ne $digest){
        throw 'Canvas source changed during preview'
    }
    [pscustomobject]@{mode='canvas';captures=$frames.Count;replayed=$again.Count;rejected=$invalid.Count;
        hash=$first.hash;target=$first.target;sourceSha256=$digest} | ConvertTo-Json -Compress
} finally {Close-BeRunCache $lease}
