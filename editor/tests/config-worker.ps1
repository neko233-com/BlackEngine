#requires -Version 7.7
$ErrorActionPreference='Stop'
$engine=[IO.Path]::GetFullPath("$PSScriptRoot/../..")
. "$engine/scripts/guard.ps1"
$run=New-BeRunCache
$work=$run.FullName;$project="$work/worker-game"
$service=$null;$owner=$null
$prior=@{}
foreach($key in 'BLACKENGINE_WORKER_QA_TOKEN','BLACKENGINE_WORKERS_DIR','BLACKENGINE_FEED_PEM'){$prior[$key]=[Environment]::GetEnvironmentVariable($key)}
function Desk([string]$action,$inputRow){
    $encoded=[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes(($inputRow|ConvertTo-Json -Compress)))
    & "$engine/editor/tools/build-desk.ps1" -Project $project -Action $action -Edit $encoded|ConvertFrom-Json -AsHashtable
}
function Wait-JobResult($id){
    $until=[DateTime]::UtcNow.AddMinutes(5)
    do{
        Start-Sleep -Milliseconds 500
        $job=Desk Status @{worker='qa';job=$id}
        if($job.state -notin 'running','queued'){return $job}
    }while([DateTime]::UtcNow -lt $until)
    throw 'Job timed out'
}
try{
    & "$engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $project|Out-Null
    $app=(& "$engine/tools/player-identity.ps1" -Project $project).applicationId
    [void][IO.Directory]::CreateDirectory("$project/Editor")
    Copy-Item "$engine/editor/examples/build-variants.json" "$project/Editor/"
    $game="$project/src/gameplay.wang"
    $code='import "BuildVariant.wang" as Variant;'+[Environment]::NewLine+[IO.File]::ReadAllText($game)
    $code+=[Environment]::NewLine+'pub fn ConfigTag()->string{return "PINNED_SOURCE"+Variant.AppId()+Variant.Environment();}'
    [IO.File]::WriteAllText($game,$code)
    # Disposable, standalone fixture. The Worker has no checkout.
    & git -C $project init -q -b release/qa
    & git -C $project add -f -- src assets game.settings.json player.settings.json blackengine.project.json wang.toml
    & git -C $project -c core.hooksPath=/dev/null -c user.name=Fixture -c user.email=fixture@example.invalid commit -q --no-gpg-sign -m 'Fixture snapshot'
    if($LASTEXITCODE){throw 'Could not prepare private Git fixture'}
    $pin=& git -C $project rev-parse HEAD
    $identityHash=(Get-FileHash "$project/player.settings.json").Hash
    $env:BLACKENGINE_WORKERS_DIR="$work/registry"
    $env:BLACKENGINE_WORKER_QA_TOKEN=[Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
    $env:BLACKENGINE_FEED_PEM="$work/qa.pem"
    $signer=[Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
    try{[IO.File]::WriteAllText($env:BLACKENGINE_FEED_PEM,$signer.ExportPkcs8PrivateKeyPem())}finally{$signer.Dispose()}
    $portCheck=[Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
    $portCheck.Start();$port=$portCheck.LocalEndpoint.Port;$portCheck.Stop()
    $url="http://127.0.0.1:$port"
    $prepared=& "$engine/tools/config-worker.ps1" -PrepareOnly -ApplicationId $app -StateDirectory "$work/state" | ConvertFrom-Json
    if($prepared.started -or !(Test-Path -LiteralPath $prepared.executable) -or
       $prepared.sha256 -ine (Get-FileHash -LiteralPath $prepared.executable).Hash -or
       [IO.Path]::Exists("$work/state/.be") -or [IO.Path]::Exists("$work/state/service.json")){
        throw 'Preparing the optional Worker must not start or configure a service'
    }
    $shell=(Get-Process -Id $PID).Path
    $owner=Start-Process $shell -ArgumentList '-NoProfile','-Command','Start-Sleep 900' -PassThru
    $info=[Diagnostics.ProcessStartInfo]::new($shell)
    foreach($arg in '-NoProfile','-NonInteractive','-File',"$engine/tools/config-worker.ps1",'-ApplicationId',$app,'-Port',"$port",'-StateDirectory',"$work/state",'-OwnerPid',"$($owner.Id)"){$info.ArgumentList.Add($arg)}
    $info.UseShellExecute=$false
    $info.Environment['BLACKENGINE_WORKER_TOKEN']=$env:BLACKENGINE_WORKER_QA_TOKEN
    $service=[Diagnostics.Process]::Start($info)
    $end=[DateTime]::UtcNow.AddMinutes(2)
    do{
        if($service.HasExited -or [DateTime]::UtcNow -gt $end){throw 'Worker startup failed'}
        Start-Sleep -Milliseconds 200
        try{$r=Invoke-WebRequest "$url/info" -SkipHttpErrorCheck -TimeoutSec 2 -NoProxy}catch{continue}
        if($r.StatusCode -ne 401){throw 'Unauthenticated access'}
        break
    }while($true)
    $null=Desk Register @{name='qa';url=$url}
    if([IO.File]::ReadAllText("$work/registry/qa.json").Contains($env:BLACKENGINE_WORKER_QA_TOKEN)){throw 'Credential persisted'}
    (Desk Probe @{worker='qa'}).message
    if(!(Desk Pause @{worker='qa'}).paused){throw 'Queue not paused'}
    $job=Desk Build @{worker='qa';target='web';group='night';development=$true;variant='comet-qa';branch='release/qa';commit=$pin}
    if($job.sync.commit -cne $pin -or $job.sync.edits){throw 'Git commit not pinned'}
    if(!$job.sync.uploaded -or $job.sync.uploaded -ne $job.sync.chunks){throw 'Missing initial upload'}
    Start-Sleep -Milliseconds 600
    if((Desk Status @{worker='qa';job=$job.job}).state -ne 'queued'){throw 'Paused queue ran work'}
    $other=Desk Update @{worker='qa';version=2;rollout=10000;baseline=0;variant='comet-qa';target='web';branch='release/qa';commit=$pin}
    if($other.sync.sent -ne 0 -or $other.sync.id -cne $job.sync.id){throw 'Unchanged snapshot was retransmitted'}
    [IO.File]::WriteAllText($game,$code.Replace('PINNED_SOURCE','LATER_SOURCE'))
    [IO.File]::WriteAllText("$project/assets/extra.bin","Only the next snapshot contains this asset")
    $graph=Get-Content "$project/assets/game.graph.json" -Raw | ConvertFrom-Json -AsHashtable
    $graph.assets.sunset.rgb='77EE55'
    [IO.File]::WriteAllText("$project/assets/game.graph.json",($graph|ConvertTo-Json -Depth 8))
    $null=Desk Cancel @{worker='qa';job=$other.job}
    if((Desk Resume @{worker='qa'}).paused){throw 'Queue not resumed'}
    $first=Wait-JobResult $job.job
    $log=Desk Logs @{worker='qa';job=$job.job}
    $log.log
    if($first.state -ne 'succeeded'){throw $first.message}
    $download=Desk Download @{worker='qa';job=$job.job}
    if(![IO.File]::Exists($download.output)){throw 'Artifact missing'}
    $archive=[IO.Compression.ZipFile]::OpenRead($download.output)
    try{
        if(!$archive.GetEntry('index.html') -or !$archive.GetEntry('gameplay.wasm')){throw 'Missing Web Player'}
        $reader=[IO.StreamReader]::new($archive.GetEntry('gameplay.wasm').Open(),[Text.Encoding]::Latin1)
        try{$text=$reader.ReadToEnd()}finally{$reader.Dispose()}
        if(!$text.Contains('PINNED_SOURCE') -or $text.Contains('LATER_SOURCE') -or !$text.Contains('web-comet-02') -or
           !$text.Contains('staging') -or $text.Contains('orbit-license-cn')){throw 'Wrong source or variant'}
    }finally{$archive.Dispose()}
    if((Wait-JobResult $other.job).state -ne 'cancelled'){throw 'Cancellation failed'}
    $retry=Desk Retry @{worker='qa';job=$other.job}
    $hot=Wait-JobResult $retry.job
    if($hot.state -ne 'succeeded'){(Desk Logs @{worker='qa';job=$retry.job}).log;throw $hot.message}
    $info=Desk Probe @{worker='qa';variant='comet-qa';target='web'}
    if($info.jobs.Count -ne 3 -or $info.history[0].version -ne 2){throw 'Queue history mismatch'}
    if((Desk Probe @{worker='qa';variant='comet-live';target='web'}).history.Count){throw 'Cross-environment history'}
    if($identityHash -cne (Get-FileHash "$project/player.settings.json").Hash -or [IO.File]::Exists("$work/state/data/src/gameplay.wang")){throw 'Checkout mutated'}
    $delta=Desk Update @{worker='qa';version=3;rollout=10000;baseline=2;variant='comet-qa';target='web';branch='release/qa';commit=$pin;edits=$true}
    if($delta.sync.sent -le 0 -or $delta.sync.uploaded -ge $delta.sync.chunks){throw 'Expected incremental transfer'}
    $deltaResult=Wait-JobResult $delta.job
    if($deltaResult.state -ne 'succeeded'){throw $deltaResult.message}
    $scope=Desk Probe @{worker='qa';variant='comet-qa';target='web'}
    if($scope.history[0].version -ne 3 -or $scope.history[0].changed -ne 1){throw 'Local tint did not reach the hot build'}
    "Worker sync: initial $($job.sync.uploaded) chunks, unchanged $($other.sync.uploaded), changed $($delta.sync.uploaded)"
    $bad=Desk Build @{worker='qa';target='web';group='missing';development=$false;variant='comet-qa'}
    if((Wait-JobResult $bad.job).state -ne 'failed'){throw 'Invalid group accepted'}
    $again=Desk Retry @{worker='qa';job=$bad.job}
    if((Wait-JobResult $again.job).state -ne 'failed' -or $again.job -eq $bad.job){throw 'Retry lost failed job identity'}
    $errorLog=(Desk Logs @{worker='qa';job=$again.job}).log
    if(!$errorLog.Contains('scene group') -or $errorLog.Contains($env:BLACKENGINE_WORKER_QA_TOKEN)){throw 'Invalid failure log'}
    'PASS loopback Config Worker, authenticated web build, cancellation, retry, signed feed, logs, verified artifact'
}finally{
    if($owner -and !$owner.HasExited){$owner.Kill($true)}
    if($service -and !$service.HasExited -and !$service.WaitForExit(6000)){$service.Kill($true)}
    foreach($key in $prior.Keys){[Environment]::SetEnvironmentVariable($key,$prior[$key])}
    Close-BeRunCache $run
}
