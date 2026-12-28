#requires -Version 7.7
[CmdletBinding()]
param(
    [Parameter(Position=0)][ValidateSet('list','import','inspect','render','convert','story')][string]$Action = 'list',
    [Parameter(Position=1)][string]$InputPath,
    [Parameter(Position=2)][string]$Destination,
    [Parameter(Position=3)][ValidateRange(0,86400000)][int]$AtMs = 0,
    [Parameter(Position=4)][ValidateSet('en','zh-CN','zh-TW')][string]$Language = 'en',
    [ValidateRange(8,1920)][int]$Width = 1920,
    [ValidateRange(8,1080)][int]$Height = 1080,
    [string]$Signal = '',
    [ValidateRange(1,1000)][int]$Ticks = 500,
    [string[]]$Facts = @()
)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
. "$root/scripts/guard.ps1"
$lessons=[ordered]@{
    'atrium-reveal'='Establishing shot, approach and reveal'
    'checkpoint-dialogue'='Two-shot, shot and reverse shot'
    'signal-pursuit'='Tracking shot and point of view'
}

function Item([string]$Path,[bool]$Directory){
    $item=Get-Item -LiteralPath $Path -Force
    if ($item.PSIsContainer -ne $Directory -or $item.LinkType -or
        ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Expected an unlinked $(if($Directory){'directory'}else{'file'}): $Path"
    }
    return $item
}

function SmallFile([string]$Path){
    $file=Item $Path $false
    if($file.Length -lt 1 -or $file.Length -gt 128KB){throw "Invalid cinematic file size: $Path"}
    return $file
}

if($Action -eq 'list'){
    if($InputPath -or $Destination){throw 'Usage: cinematic list'}
    $rows=@(foreach($id in $lessons.Keys){
        [ordered]@{id=$id;topic=$lessons[$id];entry='main.cinematic.json';hasStory=($id -ceq 'signal-pursuit')}
    })
    ConvertTo-Json -InputObject $rows -Compress
    return
}
if($Action -eq 'import'){
    if($InputPath -cnotin @($lessons.Keys) -or !$Destination){throw 'Usage: cinematic import LESSON PROJECT'}
    $project=Item $Destination $true
    $null=SmallFile (Join-Path $project.FullName 'blackengine.project.json')
    $assets=Item (Join-Path $project.FullName 'assets') $true
    $library=Join-Path $assets.FullName 'cinematics'
    [void][IO.Directory]::CreateDirectory($library)
    $null=Item $library $true
    $target=Join-Path $library $InputPath
    if(Test-Path -LiteralPath $target){throw "Lesson already exists: $target"}
    $stage=Join-Path $library ('.import-'+[guid]::NewGuid().ToString('N'))
    [void][IO.Directory]::CreateDirectory($stage)
    try{
        $demoRoot=$root
        if ([IO.File]::Exists("$root/distribution.json")) { $demoRoot=(& "$PSScriptRoot/demo-source.ps1" -Name lessons -Action Require).root }
        $lesson=Join-Path $demoRoot "examples/cinematic-lessons/$InputPath"
        $files=@('main.cinematic.json','main.film-scene.json','README.md')
        if($InputPath -ceq 'signal-pursuit'){$files+='main.director.json'}
        foreach($leaf in $files){
            $file=SmallFile (Join-Path $lesson $leaf)
            [IO.File]::Copy($file.FullName,(Join-Path $stage $leaf))
        }
        [IO.Directory]::Move($stage,$target)
    }finally{
        if([IO.Directory]::Exists($stage)){[IO.Directory]::Delete($stage,$true)}
    }
    [ordered]@{ok=$true;lesson=$InputPath;file=(Join-Path $target 'main.cinematic.json')}|ConvertTo-Json -Compress
    return
}
if(!$InputPath){throw 'Specify the input file'}
$inputFile=SmallFile $InputPath
$extension=if($Action -eq 'convert'){'.camera-table.json'}else{'.cinematic.json'}
if(!$inputFile.Name.EndsWith($extension,[StringComparison]::Ordinal)){throw "Expected a $extension file"}
if($Action -in @('inspect','story')){
    if($Destination){throw "$Action writes no output file"}
}else{
    $outputExtension=if($Action -eq 'convert'){'.cinematic.json'}else{'.png'}
    if(!$Destination -or !$Destination.EndsWith($outputExtension,[StringComparison]::Ordinal)){
        throw "$Action requires a new $outputExtension output file"
    }
    $Destination=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Destination)
    $null=Item (Split-Path -Parent $Destination) $true
    if(Test-Path -LiteralPath $Destination){throw "Output already exists: $Destination"}
}
if($Action -eq 'story'){
    if($Signal -and $Signal -cnotmatch '\A[a-z][a-z0-9_-]{0,31}\z'){throw 'Expected a story signal ID'}
    if($Facts.Count -gt 8 -or @($Facts | Where-Object {$_ -cnotmatch '\A[a-z][a-z0-9_-]{0,31}=-?[0-9]{1,9}\z'}).Count){
        throw 'Expected up to eight FACT=INTEGER values'
    }
}elseif($Signal -or $Facts.Count){
    throw 'Signals and facts are only available in story preview'
}

$run=New-BeRunCache
try{
    if($Action -eq 'convert'){
        [IO.File]::Copy($inputFile.FullName,(Join-Path $run.FullName 'input.camera-table.json'))
    }elseif($Action -eq 'story'){
        [IO.File]::Copy($inputFile.FullName,(Join-Path $run.FullName 'timeline.cinematic.json'))
        $base=$inputFile.Name.Substring(0,$inputFile.Name.Length-'.cinematic.json'.Length)
        $director=SmallFile (Join-Path $inputFile.DirectoryName ($base+'.director.json'))
        [IO.File]::Copy($director.FullName,(Join-Path $run.FullName 'story.director.json'))
    }else{
        $stagedTimeline=Join-Path $run.FullName 'timeline.cinematic.json'
        [IO.File]::Copy($inputFile.FullName,$stagedTimeline)
        $doc=Get-Content -LiteralPath $stagedTimeline -Raw|ConvertFrom-Json -AsHashtable -Depth 40
        $leaf=$doc.scene
        if($leaf -isnot [string] -or $leaf.Length -gt 128 -or !$leaf.EndsWith('.film-scene.json',[StringComparison]::Ordinal) -or
            $leaf.StartsWith('.') -or $leaf.Contains('..') -or $leaf -cmatch '[\\/:\x00-\x1f\x7f]'){
            throw 'Timeline scene must name a sibling .film-scene.json file'
        }
        $scene=SmallFile (Join-Path $inputFile.DirectoryName $leaf)
        [IO.File]::Copy($scene.FullName,(Join-Path $run.FullName 'scene.film-scene.json'))
    }
    $app=Get-BeInstalledApp 'cinematic'
    if($app){$exe=$app.path}
    else{
        $entry=Join-Path $root 'src/tools/CinematicTimelineCli.wang'
        if(!(Test-Path -LiteralPath $entry -PathType Leaf)){throw 'Cinematic preview requires the source checkout or a Full installation'}
        $argsForBuild=@{Wang=(Get-Wang);Root=$root;Entry=$entry;OutDir=(Join-Path $run.FullName 'bin')
            TimeoutSeconds=150;SlotWaitSeconds=20;ExtraArgs=@('--backend','native','--no-plugins')}
        $exe=(Invoke-BeBuildBin @argsForBuild).Exe.FullName
    }
    Push-Location -LiteralPath $run.FullName
    try {
        $argv=@([string]$Action,[string]$AtMs,$Language,[string]$Width,[string]$Height)
        if($Action -eq 'story'){
            $chosen=if($Signal){$Signal}else{'-'}
            $argv+=@($chosen,[string]$Ticks)+$Facts
        }
        $report=Invoke-BeProcess $exe $argv 75 -SlotWaitSeconds 20
    }finally{Pop-Location}
    if($Action -in @('inspect','story')){return $report}
    $leaf=if($Action -eq 'convert'){'converted.cinematic.json'}else{'frame.png'}
    $staged=Join-Path $run.FullName $leaf
    $temp=$Destination+'.'+[guid]::NewGuid().ToString('N')+'.tmp'
    try {
        [IO.File]::Copy($staged,$temp)
        [IO.File]::Move($temp,$Destination)
    }finally{if([IO.File]::Exists($temp)){[IO.File]::Delete($temp)}}
    $data=$report|ConvertFrom-Json -AsHashtable
    $data.file=$Destination
    $data|ConvertTo-Json -Depth 7 -Compress
}finally{Close-BeRunCache $run}
