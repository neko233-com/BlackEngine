#requires -Version 7.7
# Only endpoint names and origins are persisted, outside the project. A
# project cannot supply the destination for an authenticated HTTP request.
function Get-WorkerFolder {
    $path=$env:BLACKENGINE_WORKERS_DIR
    if(!$path){$path=Join-Path $HOME '.blackengine/workers'}
    $path=[IO.Path]::GetFullPath($path)
    Assert-OutsideProject $path
    return $path
}
function Get-WorkerOrigin([string]$url) {
    $uri=[uri]$url
    if(!$uri.IsAbsoluteUri -or $uri.UserInfo -or $uri.Query -or $uri.Fragment -or $uri.AbsolutePath -ne '/' -or
       ($uri.Scheme -ne 'https' -and !($uri.Scheme -eq 'http' -and $uri.IsLoopback))){
        throw 'Worker requires an HTTPS origin or loopback HTTP. No credentials in URLs.'
    }
    $uri.GetLeftPart([UriPartial]::Authority)
}
function Get-Workers {
    $dir=Get-WorkerFolder
    if(![IO.Path]::Exists($dir)){return}
    Assert-Physical $dir $true
    foreach($file in Get-ChildItem -LiteralPath $dir -File -Filter '*.json' | Sort-Object Name){
        $id=$file.BaseName
        if($id -cnotmatch '^[a-z][a-z0-9_]{0,30}$' -or $id -ceq 'local'){continue}
        $worker=Read-Data $file.FullName 4096 | ConvertFrom-Json -AsHashtable
        $origin=Get-WorkerOrigin $worker.url
        @{id=$id;url=$origin}
    }
}
function Set-WorkerRegistration([string]$id,[string]$url,[bool]$remove){
    if($id -cnotmatch '^[a-z][a-z0-9_]{0,30}$' -or $id -ceq 'local'){throw 'Worker name must match [a-z][a-z0-9_]{0,30}'}
    $dir=Get-WorkerFolder
    [void][IO.Directory]::CreateDirectory($dir);Assert-Physical $dir $true
    $path="$dir/$id.json"
    if($remove){
        Assert-Physical $path $false
        [IO.File]::Delete($path);return
    }
    $origin=Get-WorkerOrigin $url
    $bytes=[Text.Encoding]::UTF8.GetBytes((@{url=$origin} | ConvertTo-Json -Compress))
    $file=[IO.File]::Open($path,'CreateNew','Write','None')
    try {$file.Write($bytes)} finally {$file.Dispose()}
}
function Invoke-WorkerRequest([string]$id,[string]$path,[string]$method='GET',$data=$null,[string]$outFile=''){
    $entry=Get-Workers | Where-Object id -CEQ $id
    if(!$entry){throw 'Unknown registered Worker'}
    $key='BLACKENGINE_WORKER_'+$id.ToUpperInvariant()+'_TOKEN'
    $token=[Environment]::GetEnvironmentVariable($key)
    if(!$token){throw "Set $key in the editor environment"}
    $opts=@{Uri=$entry.url+$path;Method=$method;Headers=@{'X-Build-Token'=$token};MaximumRedirection=0
        TimeoutSec=15;NoProxy=([uri]$entry.url).IsLoopback;ErrorAction='Stop';SkipHttpErrorCheck=$true}
    if($method -eq 'POST'){
        if($data -is [string]){$opts.Body=$data;$opts.ContentType='text/plain'}
        else{$opts.Body=$data|ConvertTo-Json -Compress;$opts.ContentType='application/json'}
    }
    if($outFile){$opts.OutFile=$outFile;$opts.PassThru=$true;$opts.TimeoutSec=600}
    $response=Invoke-WebRequest @opts
    if($response.StatusCode -notin 200,202){throw "Worker returned HTTP $($response.StatusCode) for $path"}
    if($outFile){return}
    if($path.EndsWith('/log')){return [string]$response.Content}
    $response.Content | ConvertFrom-Json -AsHashtable -DateKind String
}
function Send-WorkerSnapshot([string]$id,$request,$variant){
    $cache=New-BeRunCache
    try{
        $store=[IO.Directory]::CreateDirectory("$($cache.FullName)/objects").FullName
        $snapshot=New-BuildSnapshot $root $store (Get-SourceOptions $request) $variant $identity.applicationId
        $ids=@(Get-ChildItem -LiteralPath $store -File | ForEach-Object Name)
        $snapshot.sent=0L;$snapshot.uploaded=0;$snapshot.chunks=$ids.Count
        for($i=0;$i -lt $ids.Count;$i+=256){
            $batch=$ids[$i..([Math]::Min($i+255,$ids.Count-1))]
            $probe=Invoke-WorkerRequest $id '/sync/need' POST ($batch -join ',')
            foreach($hash in $probe.missing){
                if($hash -cnotin $batch){throw 'Unexpected chunk request from Worker'}
                $bytes=Read-SnapshotChunk $store $hash
                $null=Invoke-WorkerRequest $id "/sync/put/$hash" POST ([Convert]::ToHexStringLower($bytes))
                $snapshot.sent+=$bytes.Length;$snapshot.uploaded++
            }
        }
        return $snapshot
    }finally{Close-BeRunCache $cache}
}
function Invoke-RegisteredWorker($request,[string]$action){
    $id=[string]$request.worker
    $info=Invoke-WorkerRequest $id '/info'
    if($info['workerApp'] -cne $identity.applicationId){throw 'Worker is not registered for this applicationId'}
    $variant=Select-BuildVariant $request
    $scope=Get-VariantScope $variant
    $historyPath=if($scope){"/versions/$scope"}else{'/versions'}
    $result=@{worker=$id;message="$id   $($info.platform)   BE $($info.version)   $($info.jobs) jobs"}
    if($action -in 'Pause','Resume'){
        $change=Invoke-WorkerRequest $id ("/queue/"+$action.ToLowerInvariant()) 'POST' @{}
        $result.paused=$change.paused
        $result.message="$id   $action"
        return $result
    }
    if($action -eq 'Probe'){
        $jobs=(Invoke-WorkerRequest $id '/jobs').jobs
        $result.paused=$info.paused
        $result.history=@(Invoke-WorkerRequest $id $historyPath)
        $result.jobs=@($jobs | Select-Object -Last 32 | Sort-Object { [long]($_.Split('-')[0]) } -Descending)
        return $result
    }
    if($action -in 'Build','Update'){
        if($info['sync'] -cne 'be.source/1'){throw 'Update the Worker to support authenticated project sync'}
        if($variant -and $variant.review -cne 'none' -and $request['development']){throw 'Review builds require Development Build off'}
        if($action -eq 'Build'){
            $payload=@{action='first';applicationId=$identity.applicationId;target=$request.target;group=$request.group;development=$request.development}
        }
        if($action -eq 'Update'){
            $payload=@{action='hot';applicationId=$identity.applicationId;version=$request.version;baseline=$request.baseline;rollout=$request.rollout}
        }
        $sync=Send-WorkerSnapshot $id $request $variant
        $payload.snapshot=$sync.id
        $job=Invoke-WorkerRequest $id '/jobs' 'POST' $payload
        $result.sync=$sync
        $result.job=$job.id;$result.state=$job.status
        $result.message="Queued   $($job.id)   $($sync.uploaded)/$($sync.chunks) chunks   $($sync.sent) bytes"
        return $result
    }
    $job=[string]$request.job
    if($job -cnotmatch '^[0-9]{1,18}-[0-9]{1,8}$'){throw 'Select a Worker job'}
    $path="/jobs/$job"
    if($action -eq 'Retry'){
        $new=Invoke-WorkerRequest $id "$path/retry" 'POST' @{}
        return @{job=$new.id;state=$new.status;message="Retry   $($new.id)"}
    }
    if($action -eq 'Cancel'){$null=Invoke-WorkerRequest $id "$path/cancel" 'POST' @{}}
    $status=Invoke-WorkerRequest $id $path
    $result.job=$job;$result.state=$status.status
    $result.message="$job   $($status.status)   $($status.message)"
    if($action -eq 'Status' -and $status.status -eq 'succeeded'){$result.history=@(Invoke-WorkerRequest $id $historyPath)}
    if($action -eq 'Logs'){$result.log=Invoke-WorkerRequest $id "$path/log"}
    if($action -eq 'Download'){
        if($status.status -ne 'succeeded' -or $status.sha256 -cnotmatch '^[a-f0-9]{64}$'){throw 'No verified artifact available'}
        $dir=New-BuildDestination "worker-$id"
        $file="$dir/$job.zip"
        try {
            Invoke-WorkerRequest $id "$path/artifact" GET $null "$file.part"
            if((Get-FileHash -LiteralPath "$file.part").Hash -ine $status.sha256){throw 'Artifact SHA-256 mismatch'}
            [IO.File]::Move("$file.part",$file)
        } finally {[IO.File]::Delete("$file.part")}
        $result.output=$file;$result.message="SHA-256   $($status.sha256)"
    }
    return $result
}
