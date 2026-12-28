#requires -Version 7.7
# The inspector sees only a private data snapshot. No game code is run.
[CmdletBinding()]
param([Parameter(Mandatory)][ValidateSet('import','select','inspect','render','preview','stage')][string]$Action,
    [Parameter(Mandatory)][string]$Project,[string[]]$Options=@(),[string]$Stage)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
. "$PSScriptRoot/bootstrap/runtime.ps1"
. "$PSScriptRoot/resolve-gui.ps1"
. "$PSScriptRoot/spine-runtime.ps1"
$engine=Split-Path $PSScriptRoot
$root=(Get-Item -LiteralPath $Project -Force).FullName
$selection="$root/spine.scene.json"
function Checked-Input([string]$File,[long]$Max){
    $f=Get-Item -LiteralPath $File -Force
    Assert-BeRuntimePath $f.FullName
    if($f.PSIsContainer -or $f.Length -lt 1 -or $f.Length -gt $Max -or (!$IsWindows -and $f.UnixStat.ItemType -ne 'File')){throw "Invalid Spine input: $File"}
    return $f
}
function Check-Name([string]$Value){
    if($Value -cnotmatch '\A[\p{L}0-9_][\p{L}0-9_. -]{0,95}\z' -or $Value.EndsWith('.') -or $Value.EndsWith(' ') -or
        $Value -match '^(con|nul|aux|prn|com\d|lpt\d)(\.|$)'){throw "Invalid Spine asset name: $Value"}
}
function Page-Path([string]$Folder,[string]$Relative){
    if($Relative -cnotmatch '\.([pP][nN][gG])\z' -or $Relative.Length -gt 512){throw 'Expected PNG page'}
    foreach($leaf in $Relative.Split('/')){
        if(!$leaf -or $leaf.StartsWith('.') -or $leaf.Trim() -cne $leaf -or $leaf.EndsWith('.') -or
            $leaf -match '[\x00-\x1f\x7f\\:*?"<>|%#]' -or $leaf -match '^(con|nul|aux|prn|com\d|lpt\d)(\.|$)'){throw "Invalid atlas page: $Relative"}
    }
    return [IO.Path]::Combine($Folder,$Relative)
}
function Read-Report([string]$File){
    Push-Location -LiteralPath $work
    try{$output=@(Invoke-BeProcess $inspector.Exe.FullName @($File) 120 -SlotWaitSeconds 30)}
    finally{Pop-Location}
    if($output.Count -ne 1){throw 'Missing Spine inspection report'}
    $result=$output[0]|ConvertFrom-Json -AsHashtable -DateKind String
    if($result.format -cne 'be.spine-inspect/1' -or !$result.ok){throw "Spine input rejected: $($result.error)"}
    return $result
}
function Publish-Files([string]$From,[string]$To,[string[]]$Names){
    Assert-BeRuntimePath $To
    if([IO.Directory]::Exists($To)){
        foreach($key in $Names){
            $item=Checked-Input "$To/$key" 64MB
            if((Get-BeSha256File $item.FullName) -cne (Get-BeSha256File "$From/$key")){throw "Preserved modified destination $To/$key. Choose another --name."}
        }
        return $false
    }
    $scratch=Join-Path (Split-Path $To) ('.be-spine-'+[guid]::NewGuid().ToString('N'))
    try{
        foreach($key in $Names){
            $null=[IO.Directory]::CreateDirectory((Split-Path "$scratch/$key"))
            [IO.File]::Copy("$From/$key","$scratch/$key")
        }
        [IO.Directory]::Move($scratch,$To)
        return $true
    }finally{if([IO.Directory]::Exists($scratch)){[IO.Directory]::Delete($scratch,$true)}}
}
function Select-Source([string]$File,[string]$Atlas,[string]$Skeleton){
    $f=Checked-Input $File 16MB
    if($f.Extension -ieq '.atlas'){
        if($Atlas){throw 'Specify an atlas only once'}
        $Atlas=$f.FullName
        if(!$Skeleton){
            $prefix=$f.BaseName -replace '(?:-pma|\.atlas)$',''
            $candidates=@(Get-ChildItem -LiteralPath $f.DirectoryName -File |Where-Object {
                $_.Extension -in '.skel','.json' -and (($_.BaseName -replace '\.(spine|skel)$','') -replace '-(ess|pro)$','') -ceq $prefix})
            if(!$candidates.Count -or @($candidates.BaseName|Sort-Object -Unique).Count -ne 1){throw 'Missing or ambiguous skeleton. Specify --skeleton PATH.'}
            $Skeleton=($candidates|Sort-Object Extension -Descending|Select-Object -First 1).FullName
        }
        $f=Checked-Input $Skeleton 16MB
    }elseif($Skeleton){throw 'Use --skeleton only with an .atlas source'}
    if($f.Extension -notmatch '^\.(skel|json)$'){throw 'Expected .json, .skel or .atlas'}
    if(!$Atlas){
        $clean=$f.BaseName -replace '\.(spine|skel)$',''
        foreach($base in @($f.BaseName,$clean,($clean -replace '-(ess|pro)$',''))){
            foreach($suffix in '.atlas','-pma.atlas'){
                $probe=Join-Path $f.DirectoryName "$base$suffix"
                if([IO.File]::Exists($probe)){$Atlas=$probe;break}
            }
            if($Atlas){break}
        }
    }
    if(!$Atlas){throw 'No matching atlas. Specify --atlas PATH.'}
    $sheet=Checked-Input $Atlas 8MB
    if($sheet.Extension -ine '.atlas'){throw 'Expected a .atlas file'}
    return @{file=$f;atlas=$sheet}
}
$marker=Checked-Input "$root/blackengine.project.json" 4MB
if((Get-Content -LiteralPath $marker.FullName -Raw|ConvertFrom-Json -AsHashtable).format -cne 'blackengine.project/1'){throw 'Expected BlackEngine project'}
Assert-BeRuntimePath $selection
$old=$null
if([IO.File]::Exists($selection)){
    $null=Checked-Input $selection 64KB
    $old=[IO.File]::ReadAllText($selection)
    $state=$old|ConvertFrom-Json -AsHashtable -DateKind String
    if($state.format -cne 'be.spine-scene/1'){throw 'Preserved unrecognized spine.scene.json'}
}
$pos=0;$first='';$name='';$atlasFile='';$skeletonFile='';$details=$false
$play=[ordered]@{}
if($Action -in 'import','select','render'){
    if(!$Options.Count){throw 'Missing source, selection name or render output'}
    $first=$Options[0];$pos++
}
if($Action -notin 'import','select'){
    if(!$old){throw 'No selected Spine asset. Use be spine import PROJECT FILE.'}
    $name=$state.name;$play=$state.play
    if($play -isnot [Collections.IDictionary]){throw 'Invalid Spine playback settings'}
}
if($Action -eq 'select'){$name=$first}
$seen=[Collections.Generic.HashSet[string]]::new()
while($pos -lt $Options.Count){
    $flag=$Options[$pos];$pos++
    if($flag -ceq '--details'){$details=$true;continue}
    $new=$seen.Add($flag)
    if($pos -ge $Options.Count -or (!$new -and $flag -cnotin '--skin','--slot')){throw "Duplicate or missing value for $flag"}
    $v=$Options[$pos];$pos++
    switch -CaseSensitive ($flag){
        '--runtime' {
            if($Action -ne 'import' -or $v -cnotin 'portable','official'){throw 'Use --runtime portable|official on import'}
            $play.runtime=$v
        }
        '--physics' {
            if($v -cnotin 'on','off'){throw 'Use --physics on|off'}
            $play.physics=$v -ceq 'on'
        }
        '--name' {if($Action -ne 'import'){throw 'Use --name during import'};$name=$v}
        '--atlas' {if($Action -ne 'import'){throw 'Use --atlas during import'};$atlasFile=$v}
        '--skeleton' {if($Action -ne 'import'){throw 'Use --skeleton during import'};$skeletonFile=$v}
        '--animation' {$play.animation=$v}
        '--expression' {$play.expression=$v}
        '--skin' {if($new){$play.skins=@()};$play.skins+=@($v)}
        '--slot' {
            $pair=$v.Split('=',2);if($pair.Count -ne 2){throw 'Expected slot=attachment'}
            if($new){$play.slots=@()};$play.slots+=@(@{slot=$pair[0];item=$pair[1]})
        }
        '--mouth' {if($v -cnotmatch '^(0(\.\d+)?|1(\.0+)?)$'){throw 'Expected opening 0..1'};$play.mouth=[double]::Parse($v,[cultureinfo]::InvariantCulture)}
        '--jaw' {$play.jaw=$v}
        '--lips' {$play.lips=$v}
        '--sample' {if($v -cnotmatch '^\d{1,8}$' -or [long]$v -gt 86400000){throw 'Expected sample milliseconds'};$play.ms=[long]$v}
        '--frames' {if($Action -ne 'preview' -or $v -cnotmatch '^[1-9]\d{0,4}$'){throw 'Expected preview frames 1..99999'};$play.frames=[int]$v}
        default {throw "Unknown Spine option: $flag"}
    }
}
if($Action -eq 'import'){
    $inputFiles=Select-Source $first $atlasFile $skeletonFile
    if(!$name){$name=$inputFiles.file.BaseName}
    Check-Name $name
}else{
    Check-Name $name
    $folder="$root/assets/spine/$name"
    $source=@('model.skel','model.json'|Where-Object {[IO.File]::Exists("$folder/$_")})
    if($source.Count -ne 1){throw "Missing or ambiguous Spine asset: $name"}
    $inputFiles=Select-Source "$folder/$($source[0])" "$folder/model.atlas" ''
    if([IO.File]::Exists("$folder/spine-core.min.js") -or [IO.File]::Exists("$folder/Spine-Runtimes-LICENSE.txt")){$play.runtime='official'}
}
$filename='model'+$inputFiles.file.Extension.ToLowerInvariant()
$assetDir="$root/assets/spine/$name"
$store=if(Get-BeInstalledBundle){Get-BeInstalledData}else{$engine}
$wang=Get-Wang
$inspector=Invoke-BeBuildBin -Wang $wang -Root $engine -Entry "$engine/src/tools/SpineInspect.wang" -OutDir "$store/build/spine-inspect" -RequireOwnership -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 210 -SlotWaitSeconds 30
$run=New-BeRunCache
try{
    $work=[IO.Directory]::CreateDirectory("$($run.FullName)/model").FullName
    [IO.File]::Copy($inputFiles.file.FullName,"$work/$filename")
    [IO.File]::Copy($inputFiles.atlas.FullName,"$work/model.atlas")
    $pages=(Read-Report pages).pages
    $names=@($filename,'model.atlas')
    if($play['runtime'] -ceq 'official'){
        $existing=if($Action -ne 'import' -or [IO.Directory]::Exists($assetDir)){$assetDir}else{''}
        $names+=@(Copy-BeSpineCore "$work/$filename" $work "$store/build/spine-runtime" $existing)
    }elseif([IO.File]::Exists("$assetDir/spine-core.min.js")){
        throw 'This asset already uses the official backend. Use --runtime official or a new name.'
    }
    $bytes=0
    foreach($page in $pages){
        $path=Page-Path $inputFiles.atlas.DirectoryName $page
        $item=Checked-Input $path 64MB
        $bytes+=$item.Length;if($bytes -gt 128MB){throw 'Spine page budget exceeded'}
        $dest=Page-Path $work $page
        $null=[IO.Directory]::CreateDirectory((Split-Path $dest))
        [IO.File]::Copy($item.FullName,$dest);$names+=$page
    }
    $play.file=$filename;$play.capture=$Action -eq 'render'
    if($Action -ne 'preview' -or !$seen.Contains('--frames')){$play.frames=if($play.capture){1}else{0}}
    [IO.File]::WriteAllText("$work/play.json",($play|ConvertTo-Json -Depth 8 -Compress))
    $report=Read-Report $filename
    $report.name=$name;$report.skeleton="assets/spine/$name/$filename";$report.atlas="assets/spine/$name/model.atlas"
    if(!$details){$report.bones=$report.bones.Count;$report.slots=$report.slots.Count;$report.attachments=$report.attachments.Count}
    if($Action -eq 'stage'){
        if(!$Stage -or [IO.Path]::Exists($Stage)){throw 'Expected a new staging directory'}
        $null=Publish-Files $work $Stage ($names+@('play.json'))
        return $report
    }
    if($Action -in 'import','select'){
        $code=[IO.Directory]::CreateDirectory("$($run.FullName)/source").FullName
        $files=@('Atlas.wang','Data.wang','Export.wang','Pose.wang','Skel.wang','Runtime.wang','Document.wang',
            'CoreAdapter.wang','MacCore.wang','Official.wang')
        foreach($part in $files){
            $src=if($part -eq 'Document.wang'){"$engine/packages/BlackEngine-Live2D/src/Document.wang"}else{"$engine/src/lib/spine/$part"}
            $body=[IO.File]::ReadAllText($src).Replace('../../../packages/BlackEngine-Live2D/src/Document.wang','Document.wang')
            [IO.File]::WriteAllText("$code/$part",$body)
        }
        Assert-BeRuntimePath $assetDir
        $next=[ordered]@{format='be.spine-scene/1';name=$name;play=$play}|ConvertTo-Json -Depth 8
        if([Text.Encoding]::UTF8.GetByteCount($next) -gt 65536){throw 'Spine selection exceeds 64 KiB'}
        # Validate existing files before creating either new directory.
        if([IO.Directory]::Exists($assetDir)){$null=Publish-Files $work $assetDir $names}
        $null=Publish-Files $code "$root/src/be/spine" $files
        $report.imported=Publish-Files $work $assetDir $names
        if($old -cne $next){
            $tmp="$selection.$([guid]::NewGuid().ToString('N')).tmp"
            try{
                [IO.File]::WriteAllText($tmp,$next)
                if($old -and [IO.File]::ReadAllText($selection) -cne $old){throw 'Concurrent Spine selection change'}
                [IO.File]::Move($tmp,$selection,($null -ne $old))
            }finally{[IO.File]::Delete($tmp)}
        }
    }
    if($Action -in 'render','preview'){
        if(!$IsMacOS){throw 'Spine native preview requires macOS'}
        if($play.capture){
            $output=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($first)
            if([IO.Path]::Exists($output) -or [IO.Path]::GetExtension($output) -ine '.png'){throw 'Choose a new PNG output path'}
        }
        Push-Location "$engine/editor"
        try{$hostBin=Invoke-BeBuildBin -Wang $wang -Root "$engine/editor" -Entry src/SpineHost.wang -OutDir "$store/build/spine-stage" -LockedEditor -RequireOwnership -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300 -SlotWaitSeconds 30}
        finally{Pop-Location}
        Push-Location $work
        try{$lines=@(Invoke-BeProcess $hostBin.Exe.FullName @() 28800 -EditorShell -SlotWaitSeconds 30 |Where-Object {$_ -clike '{*'})}
        finally{Pop-Location}
        if($lines.Count -ne 1){throw 'Missing Spine GPU report'}
        $report.gpu=$lines[0]|ConvertFrom-Json -AsHashtable
        if($play.capture){[IO.File]::Copy("$work/frame.png",$output);$report.output=$output;$report.sha256=Get-BeSha256File $output}
    }
    $report|ConvertTo-Json -Depth 10 -Compress
}finally{Close-BeRunCache $run}
