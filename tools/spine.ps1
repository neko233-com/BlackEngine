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
function Publish-SpineLibrary([string]$From,[string]$To,[string[]]$Files){
    # 0.4.11 generated a different standalone API. Upgrade only an exact
    # generated directory. Preserve edited or extended libraries unchanged.
    Assert-BeRuntimePath $To
    $legacy=@{
        'Atlas.wang'='d59412858b7eea177e36f0949b7ae4825edce6ec93f753300435ed05e53e5b81'
        'CoreAdapter.wang'='7bb3a2071393879b962d7e3ab223aed846cb3741431efc3fb5400d5a30febc1c'
        'Data.wang'='c1be31be3b5f1eabec09e97e1da97e61f5ec2b3ae6508ff7b6ce6c1043891825'
        'Document.wang'='c7442a4f78fac7be9bd44ae1941829a9c96b39b558e38f63e81e635057b0735a'
        'Export.wang'='62807466905daefed3aabd25d9923c0da5478fd0e0437a92efffb373e39ff905'
        'MacCore.wang'='1ed0399ef0062349d3eb20009d1daf08a7de0e10394f28762a418b6230168d33'
        'Official.wang'='39662e7fe2debd40cf6b7d3711df946e9432c631577f7dfb838dde233693f203'
        'Pose.wang'='4fdd2cd0a658f14a24e54be35f08017fb09515059bea72fc1f53c1c6e0bc3840'
        'Runtime.wang'='b98865476994315b8ef9b86127f36e6f424996306850bbac4b14177f8d562381'
        'Skel.wang'='34ce836b7d029f1999885f3ea9d5c11458a8403b243836d645a8098040283119'
    }
    $previous=$false
    if([IO.Directory]::Exists($To)){
        $previous=@(Get-ChildItem -LiteralPath $To -Force).Count -eq $legacy.Count
        foreach($name in $legacy.Keys){
            if(!$previous -or ![IO.File]::Exists("$To/$name")){$previous=$false;break}
            $entry=Checked-Input "$To/$name" 1MB
            if((Get-BeSha256File $entry.FullName) -ine $legacy[$name]){$previous=$false;break}
        }
    }
    if(!$previous){return Publish-Files $From $To $Files}
    $parent=Split-Path $To
    $nonce=[guid]::NewGuid().ToString('N')
    $new="$parent/.spine-new-$nonce"
    $backup="$parent/.spine-previous-$nonce"
    $null=Publish-Files $From $new $Files
    [IO.Directory]::Move($To,$backup)
    try{
        foreach($file in $legacy.Keys){
            if((Get-BeSha256File "$backup/$file") -ine $legacy[$file]){throw 'The project library changed during migration'}
        }
        [IO.Directory]::Move($new,$To)
    }catch{
        if(![IO.Path]::Exists($To)){[IO.Directory]::Move($backup,$To)}
        throw
    }
    # Old files are preserved outside the compiled sources.
    $history="$root/build/spine-0.4.11-$nonce"
    try{
        Assert-BeRuntimePath $history
        $null=[IO.Directory]::CreateDirectory((Split-Path $history))
        [IO.Directory]::Move($backup,$history)
    }catch{Write-Warning "Previous generated modules retained at $backup"}
    return $true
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
            if($Action -ne 'import' -or $v -cnotin 'portable','wang'){throw 'Use --runtime wang. Official runtimes are only used in tests.'}
            $play.runtime='wang'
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
    $play.runtime='wang'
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
        $files=@('Atlas.wang','Data.wang','Export.wang','Pose.wang','Skel.wang','Runtime.wang','Document.wang')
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
        $null=Publish-SpineLibrary $code "$root/src/be/spine" $files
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
