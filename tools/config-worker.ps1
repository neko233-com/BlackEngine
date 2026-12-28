#requires -Version 7.7
# Dedicated Build Config queue. Bind to loopback and use a TLS reverse
# proxy or authenticated port forwarding to expose it to a remote editor.
param([Parameter(Mandatory,ParameterSetName='Checkout')][string]$Project,
    [Parameter(Mandatory,ParameterSetName='Snapshot')][string]$ApplicationId,
    [ValidateRange(1024,65535)][int]$Port=6572,[switch]$PrepareOnly,
    [string]$StateDirectory,[int]$OwnerPid=0,[ValidateRange(30,7200)][int]$TimeoutSeconds=1800)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$engine=Split-Path $PSScriptRoot
. "$engine/scripts/guard.ps1"
. "$engine/editor/tools/build-helpers.ps1"
$snapshotOnly=$PSCmdlet.ParameterSetName -ceq 'Snapshot'
if($snapshotOnly){
    $app=& "$PSScriptRoot/player-identity.ps1" -ApplicationId $ApplicationId
}else{
    $root=[IO.Path]::GetFullPath($Project)
    Assert-Physical $root $true
    $app=(& "$PSScriptRoot/player-identity.ps1" -Project $root -RequireGraph).applicationId
}
if(!$PrepareOnly -and $env:BLACKENGINE_WORKER_TOKEN -cnotmatch '^[A-Za-z0-9._~-]{24,128}$'){throw 'Set BLACKENGINE_WORKER_TOKEN (24–128 URL-safe characters)'}
if(!$StateDirectory){$StateDirectory=Join-Path $HOME ".blackengine/config-worker/$app"}
$state=[IO.Path]::GetFullPath($StateDirectory)
if($snapshotOnly){$root=Join-Path $state 'data'}else{Assert-OutsideProject $state}
$jobs="$state/.be/remote-build/jobs"
[void][IO.Directory]::CreateDirectory("$state/bin")
Assert-Physical "$state/bin" $true
$binding=Get-TextHash "$app`n$root"
if([IO.Path]::Exists("$state/checkout") -and (Read-Data "$state/checkout" 128) -cne $binding){throw 'State directory belongs to another checkout'}
$ps=(Get-Process -Id $PID).Path
function Write-Atomic($file,$text){
    $tmp="$file.$([guid]::NewGuid().ToString('N')).tmp"
    try{[IO.File]::WriteAllText($tmp,$text);[IO.File]::Move($tmp,$file,$true)}finally{[IO.File]::Delete($tmp)}
}
function Set-JobState($dir,$status,$code,$message,$sha=''){
    $artifact=if($sha){'artifact.zip'}else{''}
    $row=[ordered]@{format='be.remote-build/1';id=$dir.Name;status=$status;code=$code;message=$message;sha256=$sha;artifact=$artifact}
    Write-Atomic "$($dir.FullName)/status.json" ($row|ConvertTo-Json -Compress)
}
function Publish-History {
    $text=& "$engine/editor/tools/build-desk.ps1" -Project $root -Action History -BoundApplicationId $app | ConvertFrom-Json -AsHashtable
    Write-Atomic "$state/versions.json" (ConvertTo-Json -InputObject @($text.history) -Depth 5 -Compress)
}
function Owner-Alive { !$OwnerPid -or [bool](Get-Process -Id $OwnerPid -ErrorAction SilentlyContinue) }
function Invoke-ConfigJob($dir){
    $path=$dir.FullName
    $request=Read-Data "$path/request.json" 4096|ConvertFrom-Json -AsHashtable
    if($request.applicationId -cne $app -or $request.action -cnotin 'first','hot'){throw 'Worker application mismatch'}
    if($snapshotOnly -and !$request['snapshot']){throw 'This worker requires a synchronized snapshot'}
    if(!$snapshotOnly -and (& "$engine/tools/player-identity.ps1" -Project $root -RequireGraph).applicationId -cne $app){throw 'Worker checkout changed'}
    if([IO.File]::Exists("$path/cancel")){Set-JobState $dir cancelled 1 'Cancelled before start';return}
    $request.worker='local'
    $action=if($request.action -ceq 'first'){'Build'}else{'Update'}
    $summary=if($action -eq 'Build'){"$($request.target) group=$($request.group) development=$($request.development)"}else{"v$($request.version) baseline=$($request.baseline) rollout=$($request.rollout)"}
    $log="$([DateTime]::UtcNow.ToString('s')) $action $app $summary"
    if($request['snapshot']){$log+="`nsnapshot=$($request.snapshot)"}
    Write-Atomic "$path/log.txt" $log
    Set-JobState $dir running 0 $summary
    $edit=[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes(($request|ConvertTo-Json -Compress)))
    $start=[Diagnostics.ProcessStartInfo]::new($ps)
    foreach($arg in '-NoProfile','-NonInteractive','-File',"$engine/editor/tools/build-desk.ps1",'-Project',$root,'-Action',$action,'-Edit',$edit){
        $start.ArgumentList.Add($arg)
    }
    if($request['snapshot']){
        $start.ArgumentList.Add('-ObjectStore');$start.ArgumentList.Add("$state/objects")
        $start.ArgumentList.Add('-BoundApplicationId');$start.ArgumentList.Add($app)
    }
    $start.WorkingDirectory=$engine;$start.UseShellExecute=$false
    $start.RedirectStandardError=$start.RedirectStandardOutput=$true
    foreach($key in @($start.Environment.Keys)){
        if($key -like 'BLACKENGINE_WORKER*' -or ($action -eq 'Build' -and $key -eq 'BLACKENGINE_FEED_PEM')){[void]$start.Environment.Remove($key)}
    }
    $child=[Diagnostics.Process]::Start($start)
    try {
        $stdout=$child.StandardOutput.ReadToEndAsync();$stderr=$child.StandardError.ReadToEndAsync()
        $timer=[Diagnostics.Stopwatch]::StartNew()
        while(!$child.WaitForExit(200)){
            if([IO.File]::Exists("$path/cancel") -or !(Owner-Alive) -or $server.HasExited){
                $child.Kill($true);$child.WaitForExit()
                Set-JobState $dir cancelled 1 'Cancelled during build'
                Write-Atomic "$path/log.txt" "$log`nCancelled";return
            }
            if($timer.Elapsed.TotalSeconds -gt $TimeoutSeconds){throw 'Build timed out'}
        }
        if($child.ExitCode){
            $errorText=$stderr.Result.Replace($root,'<project>').Replace($engine,'<engine>')
            if($errorText.Length -gt 2800){$errorText=$errorText.Substring($errorText.Length-2800)}
            Write-Atomic "$path/log.txt" "$log`n$errorText"
            throw 'Build failed. Inspect job log.'
        }
        $report=$stdout.Result |ConvertFrom-Json -AsHashtable
        $out=[IO.Path]::GetFullPath($report.output)
        if(!$out.StartsWith("$root$([IO.Path]::DirectorySeparatorChar)build$([IO.Path]::DirectorySeparatorChar)",[StringComparison]::Ordinal)){throw 'Unexpected output path'}
        Assert-Physical $out $true
        if($report['source']){
            Write-Atomic "$path/source.json" ($report.source | ConvertTo-Json -Compress -Depth 6)
            $log+="`ncommit=$($report.source.commit) edits=$($report.source.edits) variant=$($report.source.variant) app=$($report.source.applicationId)"
            if($report.source['appId']){$log+="`nAppID=$($report.source.appId) env=$($report.source.environment) market=$($report.source.market) review=$($report.source.review)"}
        }
        if($action -eq 'Update'){
            if($report['scope'] -cmatch '^[a-f0-9]{64}$'){
                Write-Atomic "$state/history-$($report.scope).json" (ConvertTo-Json -InputObject @($report.history) -Depth 5 -Compress)
            }else{Publish-History}
        }
        if(Get-ChildItem -LiteralPath $out -Recurse -Force -Attributes ReparsePoint){throw 'Linked build output refused'}
        [IO.Compression.ZipFile]::CreateFromDirectory($out,"$path/artifact.part")
        if([IO.FileInfo]::new("$path/artifact.part").Length -gt 128MB){throw 'Artifact exceeds 128 MiB Worker transport limit'}
        [IO.File]::Move("$path/artifact.part","$path/artifact.zip")
        $sha=(Get-FileHash "$path/artifact.zip").Hash.ToLowerInvariant()
        Write-Atomic "$path/log.txt" "$log`n$($report.message)`n$($timer.ElapsedMilliseconds) ms`nSHA256 $sha"
        Set-JobState $dir succeeded 0 $report.message $sha
    } finally {
        if(!$child.HasExited){$child.Kill($true)}
        $child.Dispose()
        [IO.File]::Delete("$path/artifact.part")
    }
}
if([IO.Path]::Exists("$state/.running")){Assert-Physical "$state/.running" $false}
$lock=[IO.File]::Open("$state/.running",'OpenOrCreate','ReadWrite','None')
$server=$null
try{
    # Preparing an isolated executable never reads a credential, opens a
    # socket, or creates a job queue. Starting it is a separate host action.
    $tool=Invoke-BeBuildBin -Wang (Get-Wang) -Root $engine -Entry "$engine/src/tools/RemoteBuildServer.wang" -OutDir "$state/bin" -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300 -SlotWaitSeconds 30 -RequireOwnership
    if($PrepareOnly){
        [ordered]@{format='be.worker-preparation/1';applicationId=$app;started=$false;executable=$tool.Exe.FullName
            sha256=(Get-FileHash -LiteralPath $tool.Exe.FullName).Hash.ToLowerInvariant()} | ConvertTo-Json -Compress
        return
    }
    [void][IO.Directory]::CreateDirectory($jobs)
    Assert-Physical $jobs $true
    if($snapshotOnly){[void][IO.Directory]::CreateDirectory($root);Assert-Physical $root $true}
    $config="$state/service.json"
    Write-Atomic $config (@{format='be.remote-build/1';enabled=$true;bind='127.0.0.1';port=$Port;allowLan=$false;password='disabled';token=''}|ConvertTo-Json -Compress)
    if([IO.File]::Exists("$state/paused")){Assert-Physical "$state/paused" $false}
    Write-Atomic "$state/checkout" $binding
    Publish-History
    $launch=[Diagnostics.ProcessStartInfo]::new($tool.Exe.FullName)
    $launch.WorkingDirectory=$state;$launch.UseShellExecute=$false
    foreach($arg in '--root',$state,'--config',$config,'--worker-app',$app,'--bind','127.0.0.1','--port',"$Port"){$launch.ArgumentList.Add($arg)}
    $server=[Diagnostics.Process]::Start($launch)
    while(!$server.HasExited -and (Owner-Alive)){
        foreach($dir in Get-ChildItem -LiteralPath $jobs -Directory|Where-Object Name -CMatch '^[0-9]+-[0-9]+$'|Sort-Object CreationTimeUtc){
            if(![IO.File]::Exists("$($dir.FullName)/status.json")){continue}
            $row=Read-Data "$($dir.FullName)/status.json" 4096|ConvertFrom-Json
            if($row.status -eq 'running'){Set-JobState $dir failed 4 'Worker interrupted';continue}
            if($row.status -ne 'queued'){continue}
            if([IO.File]::Exists("$state/paused") -and [IO.File]::ReadAllText("$state/paused") -ceq 'true' -and
                ![IO.File]::Exists("$($dir.FullName)/cancel")){continue}
            try {Invoke-ConfigJob $dir}
            catch {Set-JobState $dir failed 4 ($_.Exception.Message.Substring(0,[Math]::Min(400,$_.Exception.Message.Length)))}
            break
        }
        Start-Sleep -Milliseconds 300
    }
    if($server.HasExited -and $server.ExitCode){throw "Worker server exited with code $($server.ExitCode)"}
}finally{
    if($server -and !$server.HasExited){$server.Kill($true)}
    $lock.Dispose()
}
