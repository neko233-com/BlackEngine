#requires -Version 7.5
# Same ordered commands for a human-readable report and JSON Lines.
param(
    [ValidateSet('material','model','animation','audio','canvas')][string]$Mode='material',
    [string]$Model,
    [string]$Clip,
    [string[]]$Commands=@(),
    [switch]$JsonLines,
    [switch]$DataOnly,
    $ReportLease
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=Split-Path $PSScriptRoot
. "$PSScriptRoot/guard.ps1"
$Mode=$Mode.ToLowerInvariant()
if($DataOnly -and (!$JsonLines -or $Mode -ne 'canvas')){throw 'DataOnly requires canvas and JsonLines'}
if($Commands.Count -gt 256){throw 'Maximum 256 preview commands'}
$entry='src/tools/PreviewCli.wang'
$staged='preview.obj'
$limit=4MB
if($Mode -eq 'audio'){$entry='src/tools/WavePreview.wang';$staged='preview.wav';$limit=32MB}
if($Mode -eq 'canvas'){$entry='src/tools/CanvasPreview.wang';$staged='preview.canvas';$limit=32KB}
if($Mode -ne 'material'){
    $ext=[IO.Path]::GetExtension($staged)
    if(!$Model){throw "Specify a $ext file after $Mode"}
    $mesh=Get-Item -LiteralPath $Model
    if($mesh.PSIsContainer -or $mesh.LinkType -or $mesh.Extension -ine $ext -or $mesh.Length -lt 1 -or $mesh.Length -gt $limit){
        throw "Expected a regular $ext file of at most $limit bytes"
    }
}elseif($Model){throw 'The material evaluator takes no mesh argument'}
$prefix='pwsh -NoProfile -File ./tools/be.ps1 preview '+$Mode
if($Mode -ne 'material'){
    $prefix+=" '"+($mesh.FullName -replace "['\u2018\u2019\u201a\u201b]",'$0$0')+"'"
}
if($Mode -eq 'animation'){
    if(!$Clip){throw 'Specify a .clip file after the OBJ'}
    $motion=Get-Item -LiteralPath $Clip
    if($motion.PSIsContainer -or $motion.LinkType -or $motion.Extension -ine '.clip' -or $motion.Length -lt 1 -or $motion.Length -gt 32KB){
        throw 'Expected a regular motion file of at most 32 KiB'
    }
    $prefix+=" '"+($motion.FullName -replace "['\u2018\u2019\u201a\u201b]",'$0$0')+"'"
}elseif($Clip){throw 'Only animation accepts a motion file'}
if(!$Commands.Count -and $Mode -in 'audio','canvas'){$Commands=@('capture')}
elseif(!$Commands.Count){
    $Commands=@(foreach($t in 0..15){'seek='+($t*250);'capture'})
}elseif($Commands[-1] -cne 'capture'){$Commands+='capture'}
if($Commands.Count -gt 256 -or @($Commands -ceq 'capture').Count -gt 48){throw 'Preview limit exceeded'}
foreach($c in $Commands){
    if($Mode -eq 'canvas'){
        if($c -cmatch '\A(?:capture|ortho|perspective|cover=[01])\z'){continue}
        if($c -cmatch '\Adepth=([1-9][0-9]{3,4})\z' -and [int]$Matches[1] -ge 2000 -and [int]$Matches[1] -le 12000){continue}
        if($c -cmatch '\Ayaw=(0|-?[1-9][0-9]?)\z' -and [Math]::Abs([int]$Matches[1]) -le 75){continue}
        if($c -cmatch '\Aopacity=(0|[1-9][0-9]{0,2})\z' -and [int]$Matches[1] -le 255){continue}
        if($c -cmatch '\Atick=(0|[1-9][0-9]{0,9})\z' -and [long]$Matches[1] -le 2147483647){continue}
        if($c -cmatch '\Aprobe=(0|[1-9][0-9]{0,2}),(0|[1-9][0-9]{0,2})\z' -and
           [int]$Matches[1] -lt 768 -and [int]$Matches[2] -lt 432){continue}
        throw "Invalid canvas preview token: $c"
    }
    if($Mode -eq 'audio'){
        if($c -cnotmatch '\A(?:capture|(?:seek|span)=[0-9]{1,9})\z'){throw "Invalid audio preview token: $c"}
        continue
    }
    if($c -cnotmatch '\A(?:capture|auto|flash=(?:mono|black|white|off)|color=[a-fA-F0-9]{6}|(?:seek|step|bloom|saturation|fov|roughness|metallic)=[0-9]{1,6})\z'){
        throw "Invalid preview token: $c"
    }
}
$run=New-BeRunCache
try {
    $base=$run.FullName
    $wang=Get-Wang
    if($Mode -eq 'animation'){Copy-Item -LiteralPath $motion.FullName -Destination "$base/motion.clip"}
    if($Mode -ne 'material'){
        $source=[IO.File]::Open($mesh.FullName,'Open','Read','Read')
        try {
            if($source.Length -lt 1 -or $source.Length -gt $limit){throw 'Preview input changed size'}
            $copy=[IO.File]::Open("$base/$staged",'CreateNew','Write','None')
            try {$source.CopyTo($copy)} finally {$copy.Dispose()}
        } finally {$source.Dispose()}
    }
    $build = Invoke-BeBuildBin -Wang $wang -Entry (Join-Path $root $entry) -OutDir "$base/bin" -Root $root `
        -ExtraArgs @('--backend', 'native', '--no-plugins') -TimeoutSeconds 240
    Push-Location -LiteralPath $base
    try {
        $argv=@('--preview',$Mode)+$Commands
        if($DataOnly){$argv[0]='--inspect'}
        # Never treat a native panic as JSON or publish a partial stream.
        $stderr="$base/render.err"
        try {
            $exe=Join-Path "$base/bin" (Get-BeExecutableName 'blackengine')
            $lines=@(Invoke-BeProcess $exe $argv 180 -ErrorFile $stderr)
        }catch{
            if(Test-Path -LiteralPath $stderr){
                $detail=Get-Content -LiteralPath $stderr -TotalCount 8
                if($detail){throw "Preview failed. $($detail -join ' ')"}
            }
            throw
        }
        if($DataOnly){
            if($lines.Count -ne @($Commands -ceq 'capture').Count -or
               (Get-ChildItem -LiteralPath $base -File -Filter '*.png')){throw 'Unexpected canvas data output'}
            foreach($line in $lines){
                $row=$line|ConvertFrom-Json -AsHashtable
                $expectedFields=6
                if($row.Contains('targetUid')){
                    $expectedFields=9
                    foreach($field in 'targetUid','tick','particles'){
                        if($row[$field] -isnot [long] -or $row[$field] -lt 0){throw "Invalid canvas field $field"}
                    }
                }
                if($row.Count -ne $expectedFields -or $row.hash -isnot [string] -or $row.hash -cnotmatch '^-?[0-9]+$'){
                    throw 'Invalid canvas data'
                }
                foreach($field in 'surface','target','localX','localY','pixels'){
                    if($row[$field] -isnot [long]){throw "Invalid canvas field $field"}
                }
            }
            $lines
            return
        }
        $frames=@($lines | ForEach-Object {
            $frame=ConvertFrom-Json -InputObject $_ -AsHashtable
            if($frame.file -cnotmatch '^frame-[0-9]+\.png$' -or $frame.hash -isnot [string] -or $frame.hash -cnotmatch '^-?[0-9]+$'){
                throw 'Unexpected frame metadata'
            }
            if($Mode -eq 'canvas'){
                $seek=if($frame.Contains('tick')){" tick=$($frame.tick)"}else{''}
                $frame.command=$prefix+$seek+" $($frame.projection) depth=$($frame.depth) yaw=$($frame.yaw) opacity=$($frame.opacity) cover=$($frame.cover) probe=$($frame.probeX),$($frame.probeY) capture"
                $frame
                return
            }
            if($Mode -eq 'audio'){
                $frame.command=$prefix+" seek=$($frame.time_ms) span=$($frame.span_ms) capture"
                $frame
                return
            }
            $command=$prefix
            if($frame.Contains('flash')){
                if($frame.flash -cnotin 'mono','black','white' -or $frame.flash_start_ms -isnot [long] -or
                    $frame.flash_start_ms -lt 0 -or $frame.flash_start_ms -gt 4000){throw 'Unexpected flash metadata'}
                $command+=" seek=$($frame.flash_start_ms) flash=$($frame.flash)"
            }
            $command+=" seek=$($frame.time_ms) fov=$($frame.fov) bloom=$($frame.bloom) saturation=$($frame.saturation) color=$($frame.color)"
            if($Mode -eq 'material'){$command+=" roughness=$($frame.roughness) metallic=$($frame.metallic)"}
            $frame.command=$command+' capture'
            $frame
        })
    } finally {Pop-Location}
    if($frames.Count -ne @($Commands -ceq 'capture').Count){throw 'Incomplete frame collection'}
    $data=[ordered]@{mode=$Mode;frames=$frames;renderer='software';schema='blackengine.preview/1'}
    if($Mode -ne 'material'){$data.sourceSha256=(Get-FileHash -LiteralPath "$base/$staged").Hash}
    if($Mode -eq 'animation'){$data.clipSha256=(Get-FileHash -LiteralPath "$base/motion.clip").Hash}
    $json=$data | ConvertTo-Json -Depth 6 -Compress -EscapeHandling EscapeHtml
    $template=[IO.File]::ReadAllText("$root/tools/preview-report.html")
    $html=$template.Replace('__BE_DATA__',$json)
    $id=[Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($html))).Substring(0,24)
    $folder=$root
    if($ReportLease){
        $dir=Get-Item -LiteralPath $ReportLease.FullName
        if(!$dir.PSIsContainer -or $dir.LinkType -or $dir.Name -cnotmatch '^run-[0-9a-f]{32}$' -or
            $dir.Parent.FullName -ne (Get-BeCacheRoot) -or !$ReportLease.Lease.CanWrite -or
            (Split-Path $ReportLease.Lease.Name) -ne $dir.FullName){throw 'Expected an active test lease'}
        $folder=$dir.FullName
    }
    foreach($part in 'build','previews',$id){
        $d=[IO.Directory]::CreateDirectory((Join-Path $folder $part))
        if($d.Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Unsafe preview output directory'}
        $folder=$d.FullName
    }
    # Content-addressed reports are reusable. Never overwrite a user edit.
    [IO.File]::WriteAllText("$base/report.json",$json)
    [IO.File]::WriteAllText("$base/index.html",$html)
    $files=@()
    for($i=0;$i -lt $frames.Count;$i++){
        if($frames[$i].file -cne "frame-$i.png"){throw 'Unexpected frame order'}
        $png=[IO.File]::ReadAllBytes("$base/frame-$i.png")
        if($png.Length -lt 48 -or [Convert]::ToHexString($png,0,8) -cne '89504E470D0A1A0A'){throw 'Invalid PNG'}
        $files+="frame-$i.png"
    }
    foreach($file in $files+@('report.json','index.html')){
        $dest=Join-Path $folder $file
        if([IO.File]::Exists($dest)){
            if((Get-Item -LiteralPath $dest).LinkType -or (Get-FileHash -LiteralPath $dest).Hash -ne (Get-FileHash -LiteralPath "$base/$file").Hash){throw "Conflicting output: $dest"}
        }else{[IO.File]::Copy("$base/$file",$dest,$false)}
    }
    if($JsonLines){
        foreach($frame in $frames){
            $frame.path=Join-Path $folder $frame.file
            $frame.report=Join-Path $folder 'report.json'
            $frame.schema=$data.schema
            if($Mode -ne 'material'){$frame.sourceSha256=$data.sourceSha256}
            if($Mode -eq 'animation'){$frame.clipSha256=$data.clipSha256}
            $frame.renderer=$data.renderer
            $frame.mode=$data.mode
            $frame | ConvertTo-Json -Depth 4 -Compress
        }
    }else{
        "Preview  $Mode  |  $($frames.Count) frames  |  software"
        Join-Path $folder 'index.html'
        Join-Path $folder 'report.json'
    }
} finally {Close-BeRunCache $run}
