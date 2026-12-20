#requires -Version 7.5
# Bounded 20 ms blocks without microphone, speaker or transport access.
param([Parameter(Mandatory)][string[]]$Commands,[switch]$JsonLines)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
. "$PSScriptRoot/guard.ps1"

function Assert-AudioDirectory([IO.DirectoryInfo]$Directory) {
    while($Directory){
        if(!$Directory.Exists -or $Directory.Attributes.HasFlag([IO.FileAttributes]::ReparsePoint)){
            throw 'Expected a local directory without reparse points'
        }
        $Directory=$Directory.Parent
    }
}
function Get-AudioProject([string]$Path){
    $dir=Get-Item -LiteralPath $Path -Force
    if($dir -isnot [IO.DirectoryInfo] -or $dir.FullName.StartsWith('\\')){throw 'Expected a local BlackEngine project directory'}
    Assert-AudioDirectory $dir
    $manifest=Get-Item -LiteralPath (Join-Path $dir.FullName 'blackengine.project.json') -Force
    if($manifest -isnot [IO.FileInfo] -or $manifest.Attributes.HasFlag([IO.FileAttributes]::ReparsePoint) -or $manifest.Length -gt 16384){
        throw 'Invalid project manifest'
    }
    $data=Get-Content -Raw -LiteralPath $manifest.FullName | ConvertFrom-Json -AsHashtable -Depth 12
    if($data.format -cne 'blackengine.project/1'){throw 'Invalid BlackEngine project format'}
    return $dir.FullName
}
function Get-ExistingAudioSnapshot([string]$Project){
    $folder=Join-Path $Project 'Editor'
    if([IO.Directory]::Exists($folder)){Assert-AudioDirectory ([IO.DirectoryInfo]::new($folder))}
    elseif(Test-Path -LiteralPath $folder){throw 'Expected an Editor directory'}
    $dest=Join-Path $folder 'audio-monitor.json'
    $existing=Get-Item -LiteralPath $dest -Force -ErrorAction SilentlyContinue
    if($existing){
        if($existing -isnot [IO.FileInfo] -or $existing.Attributes.HasFlag([IO.FileAttributes]::ReparsePoint) -or $existing.Length -gt 393216){
            throw 'Refusing to replace a linked or oversized audio snapshot'
        }
        $previous=[IO.File]::ReadAllText($dest)
        $old=ConvertFrom-Json -InputObject $previous -AsHashtable -Depth 5
        if(!(($old.schema -ceq 'blackengine.audio/1' -and $old.Count -eq 23) -or
              ($old.schema -ceq 'blackengine.audio-series/1' -and $old.Count -eq 3 -and $old.Contains('blocks') -and $old.Contains('firstMs')))){
            throw 'Refusing to replace an unrelated file'
        }
        return $previous
    }
    return ''
}
function Write-AudioSnapshot([string]$Project,[string]$Text,[string]$Baseline){
    $folder=Join-Path $Project 'Editor'
    if(![IO.Directory]::Exists($folder)){[void][IO.Directory]::CreateDirectory($folder)}
    Assert-AudioDirectory ([IO.DirectoryInfo]::new($folder))
    $dest=Join-Path $folder 'audio-monitor.json'
    $scratch=Join-Path $folder ('.audio-monitor-'+[guid]::NewGuid().ToString('N')+'.tmp')
    $stream=[IO.File]::Open($scratch,'CreateNew','Write','None')
    try{
        try{
            $bytes=[Text.Encoding]::UTF8.GetBytes($Text)
            if($bytes.Length -gt 393216){throw 'Audio report exceeds 384 KiB'}
            $stream.Write($bytes);$stream.Flush($true)
        }finally{$stream.Dispose()}
        if((Get-ExistingAudioSnapshot $Project) -cne $Baseline){throw 'Audio snapshot changed during render'}
        [IO.File]::Move($scratch,$dest,($Baseline.Length -gt 0))
    }finally{
        if([IO.File]::Exists($scratch)){[IO.File]::Delete($scratch)}
    }
}

$inputs=[Collections.Generic.List[IO.FileInfo]]::new()
$tracks=[Collections.Generic.List[string]]::new()
$span=$null
$outputPath=$null
$seek=$null
$projectPath=$null
foreach($arg in $Commands){
    if($arg -cmatch '^seek=([0-9]{1,8})$' -and $null -eq $seek){$seek=$Matches[1];continue}
    if($arg -cmatch '^span=([0-9]{1,5})$' -and $null -eq $span){
        $span=[int]$Matches[1]
        if($span -lt 20 -or $span -gt 10000 -or $span%20){throw 'span must be 20..10000 ms in steps of 20 ms'}
        continue
    }
    if($arg -cmatch '^out=(.+)$' -and !$outputPath){
        $outputPath=[IO.Path]::GetFullPath($Matches[1],$PWD.Path)
        if($outputPath.StartsWith('\\') -or $outputPath -notmatch '\.wav$' -or (Test-Path -LiteralPath $outputPath)){
            throw 'Supply a new local .wav output path'
        }
        Assert-AudioDirectory ([IO.DirectoryInfo]::new([IO.Path]::GetDirectoryName($outputPath)))
        continue
    }
    if($arg -cmatch '^project=(.+)$' -and !$projectPath){$projectPath=Get-AudioProject $Matches[1];continue}
    if($arg -cnotmatch '^(bgm|sfx|voice|narration|mic)=(.+)$' -or $inputs.Count -ge 32){
        throw 'Expected 1..32 track=FILE.wav and optional seek=MS, span=MS, project=DIR, out=NEW.wav'
    }
    $tracks.Add($Matches[1])
    $item=Get-Item -LiteralPath $Matches[2] -Force
    if($item -isnot [IO.FileInfo] -or $item.Extension -ine '.wav' -or $item.Attributes.HasFlag([IO.FileAttributes]::ReparsePoint)){
        throw 'Expected a regular WAV file'
    }
    $inputs.Add($item)
}
if(!$inputs.Count){throw 'At least one WAV input is required'}
if($null -eq $seek){$seek='0'}
if(!$span){$span=20}
$blocks=[int]($span/20)
if($inputs.Count*$blocks -gt 4000){throw 'Use at most 4000 input blocks per invocation'}
$mode=if($outputPath){'wav'}else{'stats'}
$baseline=''
if($projectPath){$baseline=Get-ExistingAudioSnapshot $projectPath}
$run=New-BeRunCache
try{
    $base=$run.FullName
    $total=0L
    for($i=0;$i -lt $inputs.Count;$i++){
        $file=[IO.File]::Open($inputs[$i].FullName,'Open','Read','Read')
        try{
            $total+=$file.Length
            if($file.Length -lt 44 -or $file.Length -gt 32MB -or $total -gt 64MB){throw 'Limit of 32 MiB per WAV and 64 MiB total'}
            $copy=[IO.File]::Open("$base/mix-$i.wav",'CreateNew','Write','None')
            try{$file.CopyTo($copy)}finally{$copy.Dispose()}
        }finally{$file.Dispose()}
    }
    $w=Get-Wang
    Push-Location -LiteralPath $root
    try{
        Invoke-BeBuildBin -Wang $w -Entry 'src/tools/MixProbe.wang' -OutDir "$base/bin" -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 240 | Out-Null
    }finally{Pop-Location}
    Push-Location -LiteralPath $base
    try{
        $argv=@('--mix',$seek,"$blocks",$mode)+$tracks.ToArray()
        $stderr="$base/mix.err"
        $probe=Join-Path "$base/bin" (Get-BeExecutableName 'blackengine')
        try{$lines=@(Invoke-BeProcess $probe $argv 120 -ErrorFile $stderr)}
        catch{
            $detail=Get-Content -LiteralPath $stderr -TotalCount 4 -ErrorAction SilentlyContinue
            if($detail){throw "Audio probe failed. $($detail -join ' ')"}
            throw
        }
        if($lines.Count -ne $blocks){throw 'Incomplete audio snapshot series'}
        for($index=0;$index -lt $blocks;$index++){
            $sample=ConvertFrom-Json -InputObject $lines[$index] -Depth 5 -AsHashtable
            if($sample.schema -cne 'blackengine.audio/1' -or $sample.Count -ne 23 -or $sample.frames -ne 960 -or
               $sample.block -ne $index+1 -or $sample.active -ne $inputs.Count -or $sample.closed){
                throw 'Invalid audio probe output'
            }
        }
    }finally{Pop-Location}
    if($outputPath){
        $render=Get-Item -LiteralPath "$base/result.wav"
        if($render.Length -ne 44+3840*$blocks){throw 'Truncated audio output'}
        # Copy to a fresh neighbouring file and publish without overwriting.
        $parent=[IO.Path]::GetDirectoryName($outputPath)
        $tmp=Join-Path $parent ('.mix-'+[guid]::NewGuid().ToString('N')+'.tmp')
        $stream=[IO.File]::Open($tmp,'CreateNew','Write','None')
        try{
            try{
                $stream.Write([IO.File]::ReadAllBytes($render.FullName))
                $stream.Flush($true)
            }finally{$stream.Dispose()}
            [IO.File]::Move($tmp,$outputPath,$false)
        }finally{if([IO.File]::Exists($tmp)){[IO.File]::Delete($tmp)}}
    }
    if($projectPath){
        $text=$lines[0]
        if($blocks -gt 1){
            $text='{"schema":"blackengine.audio-series/1","firstMs":'+([int]$seek)+',"blocks":['+($lines -join ',')+']}'
        }
        Write-AudioSnapshot $projectPath $text $baseline
    }
    if($JsonLines){$lines;return}
    "48 kHz PCM16   $seek ms   $span ms offline   $($sample.active) inputs   $($sample.clipped) clipped samples"
    if($outputPath){"Stereo mix   $outputPath"}
    if($blocks -gt 1){"Last block of $blocks"}
    foreach($name in 'bgm','sfx','narration','voice','master'){
        $peak=$sample.tracks[$name]
        '{0,-10} L {1,8}   R {2,8}' -f $name,$peak.left,$peak.right
    }
}finally{Close-BeRunCache $run}
