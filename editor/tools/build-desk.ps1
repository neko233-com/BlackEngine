#requires -Version 7.7
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Project,
    [ValidateSet('Inspect','History','SaveConfig','SaveVariant','Build','BuildRun','Update','Restore','Workers','Probe','Pause','Resume','Register','Forget','Status','Logs','Cancel','Retry','Download')]
    [string]$Action='Inspect',
    [string]$Edit,[switch]$Summary,[string]$ObjectStore,[string]$BoundApplicationId
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/../../scripts/guard.ps1"
. "$PSScriptRoot/build-helpers.ps1"
. "$PSScriptRoot/build-releases.ps1"
. "$PSScriptRoot/build-snapshot.ps1"
. "$PSScriptRoot/build-variants.ps1"
$tools=[IO.Path]::GetFullPath("$PSScriptRoot/../../tools")
$root=[IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetFullPath($Project))
Assert-Physical $root $true
if($BoundApplicationId){
    if($Action -ne 'History' -and (!$ObjectStore -or $Action -notin 'Build','Update')){throw 'Expected an isolated worker build'}
    $identity=@{applicationId=(& "$tools/player-identity.ps1" -ApplicationId $BoundApplicationId)}
}else{$identity=& "$tools/player-identity.ps1" -Project $root -RequireGraph}
$sourceProject=$root
$releaseScope=''
$targets=@('windows','macos','linux','web','android','ios')
$hostTarget=if($IsWindows){'windows'}elseif($IsMacOS){'macos'}else{'linux'}
$configPath="$root/Editor/build-config.json"
$inputData=@{}
if($Edit){
    if($Edit.Length -gt 8192){throw 'Oversized build options'}
    $inputData=[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($Edit)) | ConvertFrom-Json -AsHashtable
    if($inputData -isnot [Collections.IDictionary]){throw 'Expected build options'}
}
function New-BuildDestination([string]$target){
    $parent="$root/build"
    [void][IO.Directory]::CreateDirectory($parent);Assert-Physical $parent $true
    [IO.Directory]::CreateDirectory("$parent/$target-$([guid]::NewGuid().ToString('N'))").FullName
}
function Get-Scenes {
    $graph=& "$tools/project-graph.ps1" -Project $sourceProject
    foreach($name in @('main')+@($graph.Packages.Keys|Where-Object {$_ -cne 'main'}|Sort-Object)){
        $slot=$graph.Slots[$name]
        if(!$slot['scene'] -or !$slot['rgb'] -or !$slot['texture']){continue}
        $file=$graph.Assets[$slot.scene].Value
        [ordered]@{group=$name;scene=[IO.Path]::GetRelativePath($sourceProject,$file).Replace('\','/')}
    }
}
function Get-VariantHistory($data){
    $row=Select-BuildVariant $data
    if($row){
        $releaseScope=Get-VariantScope $row
        $identity=@{applicationId=$row.applicationId}
    }
    Get-Releases|Select-Object -First 100
}
function Get-Desk {
    $scenes=@(Get-Scenes)
    $revision='new'
    $config=@{target=$hostTarget;group='main';development=$false}
    if([IO.Path]::Exists($configPath)){
        $raw=Read-Data $configPath 4096
        $revision=Get-TextHash $raw
        $config=$raw|ConvertFrom-Json -AsHashtable
        if($config.format -cne 'be.player-config/1' -or $config.target -cnotin $targets -or $config.development -isnot [bool]){
            throw 'Invalid Editor/build-config.json'
        }
    }
    $history=@(Get-VariantHistory $config)
    [ordered]@{hostTarget=$hostTarget;app=$identity.applicationId;version=$identity.version;build=$identity.build;revision=$revision
        config=$config;scenes=$scenes;variants=@(Get-BuildVariants);variantRevision=(Get-VariantRevision);title=$identity.title
        history=$history;signing=[bool]$env:BLACKENGINE_FEED_PEM}
}
function Assert-Options($data){
    if($data['target'] -cnotin $targets -or $data['development'] -isnot [bool] -or $data['group'] -isnot [string] -or
       $data.group -cnotin @((Get-Scenes).group)){throw 'Select a valid platform and complete scene group'}
}
function Save-PlayerConfig($data){
    Assert-Options $data
    $source=Get-SourceOptions $data
    $row=Select-BuildVariant $data
    if($row -and $row.review -cne 'none' -and $data.development){throw 'Review builds require Development Build off'}
    [void][IO.Directory]::CreateDirectory("$root/Editor");Assert-Physical "$root/Editor" $true
    $expected=$data['revision']
    $prior=if([IO.Path]::Exists($configPath)){Get-TextHash (Read-Data $configPath 4096)}else{'new'}
    if($expected -cne $prior){throw 'Build Config changed on disk. Reload first.'}
    $file="$configPath.$([guid]::NewGuid().ToString('N')).tmp"
    try {
        $value=[ordered]@{format='be.player-config/1';target=$data.target;group=$data.group;development=$data.development
            variant=[string]$data['variant'];branch=$source.branch;commit=$source.commit;edits=$source.edits}
        [IO.File]::WriteAllText($file,($value|ConvertTo-Json -Compress))
        [IO.File]::Move($file,$configPath,($prior -ne 'new'))
    } finally {[IO.File]::Delete($file)}
}
function Start-Player([string]$target,[string]$out){
    if($target -eq 'macos'){
        & /usr/bin/open "$out/BlackEngine.app"
        if($LASTEXITCODE){throw 'Unable to launch built macOS application'}
    }elseif($target -in 'windows','linux'){
        $exe=if($IsWindows){'BlackEnginePlayer.exe'}else{'BlackEnginePlayer'}
        Start-Process -FilePath "$out/$exe" -WorkingDirectory $out -RedirectStandardOutput "$out.stdout.log" -RedirectStandardError "$out.stderr.log"
    }elseif($target -eq 'web'){
        $program=(Get-Process -Id $PID).Path
        $start=[Diagnostics.ProcessStartInfo]::new($program)
        foreach($arg in '-NoProfile','-NonInteractive','-File',"$PSScriptRoot/run-web.ps1",'-Directory',$out){$start.ArgumentList.Add($arg)}
        $start.UseShellExecute=$false;$start.RedirectStandardOutput=$true;$start.RedirectStandardError=$true
        $server=[Diagnostics.Process]::Start($start)
        $line=$server.StandardOutput.ReadLineAsync()
        if(!$line.Wait(12000) -or $line.Result -cnotmatch '^http://127\.0\.0\.1:[0-9]+/$'){
            if(!$server.HasExited){$server.Kill($true)};throw 'Web preview failed to start'
        }
        Start-Process $line.Result
        return $line.Result
    }
}
function New-Player($data,[bool]$run){
    Assert-Options $data
    $target=$data.target
    if($run -and $target -notin $hostTarget,'web','android'){throw 'Build And Run requires a local desktop target, Web, or configured Android device'}
    $out=New-BuildDestination $target
    $options=@{Target=$target;Project=$sourceProject;OutDir=$out;AssetGroup=$data.group;Development=$data.development}
    if($run -and $target -eq 'android'){$options.VerifyInstall=$true}
    & "$tools/player.ps1" @options | Out-Null
    $message="Built   $target   /   $($data.group)"
    if($run){
        $url=Start-Player $target $out
        $message="Launched   $target   $url"
    }
    @{output=$out;message=$message}
}
function Invoke-DeskBuild($data,[string]$operation){
    $stage=$null;$receipt=$null
    $selection=Get-SourceOptions $data
    $row=Select-BuildVariant $data
    try {
        if($ObjectStore -or $selection.branch -or $selection.commit -or !$selection.edits -or $row){
            $stage=New-BeRunCache
            $sourceProject="$($stage.FullName)/project"
            if($ObjectStore){
                Assert-Physical $ObjectStore $true
                $digest=$data.snapshot
            }else{
                $ObjectStore=[IO.Directory]::CreateDirectory("$($stage.FullName)/objects").FullName
                $digest=(New-BuildSnapshot $root $ObjectStore $selection $row).id
            }
            $manifest=Restore-BuildSnapshot $ObjectStore $digest $sourceProject
            $base=& "$tools/player-identity.ps1" -Project $sourceProject -RequireGraph
            if($base.applicationId -cne $identity.applicationId){throw 'Snapshot does not belong to the bound project'}
            $row=$manifest.variant
            if($row){
                Assert-BuildVariant $row
                if($operation -in 'Build','BuildRun' -and $row.platform -cne $data.target){throw 'Variant platform mismatch'}
                if($row.review -cne 'none' -and $data['development']){throw 'Review builds require Development Build off'}
            }
            $identity=Set-SnapshotVariant $sourceProject $row $base
            $releaseScope=Get-VariantScope $row
            $receipt=[ordered]@{format='be.build-source/1';snapshot=$digest;commit=$manifest.commit;branch=$manifest.branch;edits=$manifest.edits
                baseApplicationId=$base.applicationId;variant=if($row){$row.id}else{'default'};applicationId=$identity.applicationId
                version=$identity.version;build=$identity.build;title=$identity.title}
            if($row){
                foreach($field in 'platform','brand','appId','environment','channel','market','review'){$receipt[$field]=$row[$field]}
            }
        }
        if($operation -in 'Build','BuildRun'){$result=New-Player $data ($operation -eq 'BuildRun')}
        else{
            $result=New-Release $data.version $data.baseline $data.rollout -Restore:($operation -eq 'Restore')
            $result.history=@(Get-Releases|Select-Object -First 100)
            $result.scope=$releaseScope
        }
        if($receipt -and $operation -ne 'Restore'){
            $result.source=$receipt
            if($operation -in 'Build','BuildRun'){
                [IO.File]::WriteAllText(($result.output+'.source.json'),($receipt|ConvertTo-Json -Depth 4))
            }
            $result.message+="   $($receipt.variant)   $($digest.Substring(0,12))"
        }
        return $result
    }finally{if($stage){Close-BeRunCache $stage}}
}
# Opening Build Config or building locally must not depend on the registry.
if($Action -in 'Workers','Register','Forget' -or ($inputData['worker'] -and $inputData.worker -cne 'local')){
    . "$PSScriptRoot/build-workers.ps1"
}
switch ($Action){
    'Workers' {$result=@{workers=@(Get-Workers)}}
    'Inspect' {$result=Get-Desk}
    'History' {$result=@{history=@(Get-VariantHistory $inputData)}}
    'SaveConfig' {Save-PlayerConfig $inputData;$result=Get-Desk}
    'SaveVariant' {$result=Save-BuildVariant $inputData}
    'Register' {Set-WorkerRegistration $inputData.name $inputData.url $false;$result=@{workers=@(Get-Workers);message='Worker registered'}}
    'Forget' {Set-WorkerRegistration $inputData.worker '' $true;$result=@{workers=@(Get-Workers);message='Worker removed'}}
    default {
        if($inputData['worker'] -and $inputData.worker -cne 'local'){
            if($Action -in 'BuildRun','Restore'){throw "$Action requires a local Worker"}
            $result=Invoke-RegisteredWorker $inputData $Action
        }elseif($Action -in 'Build','BuildRun','Update','Restore'){$result=Invoke-DeskBuild $inputData $Action}
        else{throw 'Choose a registered Worker'}
    }
}
$result | ConvertTo-Json -Depth 8 -Compress
