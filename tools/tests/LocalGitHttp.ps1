#requires -Version 7.7
# Server-side test fixture only. Supply a live New-BeRunCache directory.
# Never used to download a repository or start a production service.

function Invoke-BeFixtureGit([string]$Git,[string]$Root,[string[]]$Arguments,[byte[]]$Data) {
    $spec=[Diagnostics.ProcessStartInfo]::new($Git)
    $spec.WorkingDirectory=$Root
    $spec.UseShellExecute=$false
    $spec.CreateNoWindow=$true
    $spec.RedirectStandardOutput=$true
    $spec.RedirectStandardError=$true
    $spec.RedirectStandardInput=$true
    if ($null -ne $spec.PSObject.Properties['KillOnParentExit']) { $spec.KillOnParentExit=$true }
    foreach ($key in @($spec.Environment.Keys)) {
        if ($key -like 'GIT_*') { $null=$spec.Environment.Remove($key) }
    }
    $spec.Environment['GIT_CONFIG_NOSYSTEM']='1'
    $spec.Environment['GIT_CONFIG_GLOBAL']=if ($IsWindows) {'NUL'} else {'/dev/null'}
    $spec.Environment['GIT_TERMINAL_PROMPT']='0'
    foreach ($arg in @('-c','user.name=Fixture','-c','user.email=fixture@example.invalid','-c','core.autocrlf=false')+$Arguments) {
        $spec.ArgumentList.Add($arg)
    }
    $process=[Diagnostics.Process]::Start($spec)
    $output=[IO.MemoryStream]::new()
    try {
        $read=$process.StandardOutput.BaseStream.CopyToAsync($output)
        $errors=$process.StandardError.ReadToEndAsync()
        if ($Data.Length) { $process.StandardInput.BaseStream.WriteAsync($Data,0,$Data.Length).WaitAsync([timespan]::FromSeconds(3)).GetAwaiter().GetResult() | Out-Null }
        $process.StandardInput.Close()
        if (!$process.WaitForExit(8000)) { throw 'Local upload-pack timeout' }
        $read.WaitAsync([timespan]::FromSeconds(2)).GetAwaiter().GetResult() | Out-Null
        if ($process.ExitCode) { throw "Local fixture Git failed: $($errors.GetAwaiter().GetResult())" }
        return ,$output.ToArray()
    } finally {
        if (!$process.HasExited) { $process.Kill($true);$null=$process.WaitForExit(2000) }
        $process.Dispose()
        $output.Dispose()
    }
}

function New-BeLocalGitLibrary([string]$Git,[string]$Path,[string]$Name,[int]$Value) {
    $null=[IO.Directory]::CreateDirectory($Path)
    $null=Invoke-BeFixtureGit $Git $Path @('init','--quiet','--initial-branch=main','--object-format=sha1','--template=','.') @()
    [IO.File]::WriteAllText("$Path/README.md","Owned Git transport fixture $Name")
    $null=Invoke-BeFixtureGit $Git $Path @('add','--','README.md') @()
    $null=Invoke-BeFixtureGit $Git $Path @('commit','-q','-m','initial history') @()
    foreach ($folder in 'src','tests','examples','assets') { $null=[IO.Directory]::CreateDirectory("$Path/$folder") }
    [IO.File]::WriteAllLines("$Path/wang.toml",@('[package]',('name = "'+$Name+'"'),'version = "1.0.0"','entry = "src/Main.wang"','[dependencies]'))
    [IO.File]::WriteAllLines("$Path/src/Main.wang",@('import "Helper.wang" as helper;','pub fn Value()->int32{return helper.Number();}'))
    [IO.File]::WriteAllText("$Path/src/Helper.wang","pub fn Number()->int32{return $Value;}")
    [IO.File]::WriteAllText("$Path/src/Extra.test.wang",'@Test fn SourceOnly(){Assert(true);}')
    [IO.File]::WriteAllText("$Path/tests/Private.test.wang",'@Test fn PackageOnly(){Assert(true);}')
    [IO.File]::WriteAllText("$Path/examples/Private.wang",'fn main(){Io.Println("local example");}')
    [IO.File]::WriteAllText("$Path/assets/Private.txt",'local asset')
    $null=Invoke-BeFixtureGit $Git $Path @('add','--','wang.toml','src','tests','examples','assets') @()
    $null=Invoke-BeFixtureGit $Git $Path @('commit','-q','-m','library with fixtures') @()
    $null=Invoke-BeFixtureGit $Git $Path @('tag','v1.0.0') @()
    $commit=[Text.Encoding]::ASCII.GetString((Invoke-BeFixtureGit $Git $Path @('rev-parse','HEAD') @())).Trim()
    if ($commit -cnotmatch '^[a-f0-9]{40}$') { throw 'Missing local fixture commit' }
    $commit
}

function Start-BeLocalGitHttp {
    param([Parameter(Mandatory)][string]$Work,[ValidateRange(0,2500)][int]$DelayMs=120)
    $dir=Get-Item -LiteralPath $Work -Force
    if ($dir.Name -cnotmatch '^run-[a-f0-9]{32}$' -or !$dir.PSIsContainer -or $dir.LinkType -or
        $dir.Parent.Name -cne 'be-guard' -or $dir.Parent.LinkType -or
        ![IO.File]::Exists("$Work/.be-owner") -or (Get-Item -LiteralPath "$Work/.be-owner" -Force).LinkType) {
        throw 'Expected an owned BlackEngine run directory'
    }
    $git=(Get-Command git -CommandType Application | Select-Object -First 1).Source
    $root=Join-Path $dir.FullName ('http-fixture-'+[guid]::NewGuid().ToString('N'))
    $server=[Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
    $state=[hashtable]::Synchronized(@{Peak=0;Requests=0;Get=0;Post=0;Active=0;Stopping=$false;Ready=0
        Paths=[Collections.Concurrent.ConcurrentQueue[string]]::new();Errors=[Collections.Concurrent.ConcurrentQueue[string]]::new()})
    $jobs=[Collections.Generic.List[object]]::new()
    $service=[pscustomobject]@{Listener=$server;Jobs=$jobs;State=$state;Base='';Repos=@()}
    try {
        $server.Start(12)
        $base="http://127.0.0.1:$($server.LocalEndpoint.Port)"
        $service.Base=$base
        foreach ($name in 'alpha','bravo') {
            $value=if ($name -ceq 'alpha') {17} else {29}
            $id=New-BeLocalGitLibrary $git "$root/$name" $name $value
            $service.Repos+=[pscustomobject]@{Name=$name;Value=$value;Tag='v1.0.0';Commit=$id
                Url="$base/origin/$name.git";Mirror="$base/mirror/$name.git"
                ErrorUrl="$base/error/$name.git";Interrupt="$base/interrupt/$name.git"}
        }
        $worker={
            param($Listener,$State,$Root,$Git,$Delay,$File)
            $ErrorActionPreference='Stop'
            . $File
            [Threading.Monitor]::Enter($State.SyncRoot)
            try { $State.Ready++ } finally { [Threading.Monitor]::Exit($State.SyncRoot) }
            $timer=[Diagnostics.Stopwatch]::StartNew()
            while (!$State.Stopping -and $timer.Elapsed.TotalSeconds -lt 300) {
                try {
                    # One worker reserves an available connection. Do not race a
                    # second Accept into an unbounded wait. Transfers run in parallel.
                    $client=$null
                    [Threading.Monitor]::Enter($Listener)
                    try { if ($Listener.Pending()) { $client=$Listener.AcceptTcpClient() } }
                    finally { [Threading.Monitor]::Exit($Listener) }
                    if (!$client) { Start-Sleep -Milliseconds 5;continue }
                } catch { if (!$State.Stopping) { $State.Errors.Enqueue($_.Exception.Message) };break }
                try {
                    $client.ReceiveTimeout=4000
                    $client.SendTimeout=4000
                    Send-BeFixtureGitResponse $client.GetStream() $State $Root $Git $Delay
                } catch { $State.Errors.Enqueue($_.Exception.Message) }
                finally { $client.Dispose() }
            }
        }
        foreach ($index in 1..3) {
            $jobs.Add((Start-ThreadJob -ScriptBlock $worker -ArgumentList $server,$state,$root,$git,$DelayMs,$PSCommandPath))
        }
        $wait=[Diagnostics.Stopwatch]::StartNew()
        while ($state.Ready -lt 3 -and $wait.Elapsed.TotalSeconds -lt 5) { Start-Sleep -Milliseconds 20 }
        if ($state.Ready -lt 3) {throw 'Local HTTP fixture workers unavailable'}
        return $service
    } catch { Stop-BeLocalGitHttp $service;throw }
}

function Stop-BeLocalGitHttp($Service) {
    $Service.State.Stopping=$true
    $Service.Listener.Stop()
    foreach ($job in $Service.Jobs) {
        if (!(Wait-Job $job -Timeout 14)) {Stop-Job $job}
        Remove-Job $job
    }
    $Service.Jobs.Clear()
}

function Get-BeLocalGitHttpState($Service) {
    $s=$Service.State
    [Threading.Monitor]::Enter($s.SyncRoot)
    try {
        [pscustomobject]@{Peak=$s.Peak;Active=$s.Active;Requests=$s.Requests;Get=$s.Get;Post=$s.Post
            Paths=$s.Paths.ToArray();Errors=$s.Errors.ToArray()}
    } finally { [Threading.Monitor]::Exit($s.SyncRoot) }
}

function Send-BeFixtureGitResponse($Stream,$State,[string]$Root,[string]$Git,[int]$Delay) {
    $ascii=[Text.Encoding]::ASCII
    $request=[Text.StringBuilder]::new()
    $breaks=0
    while ($request.Length -lt 8192 -and $breaks -lt 2) {
        $c=$Stream.ReadByte()
        if ($c -lt 0) {return}
        if ($c -eq 10) {$breaks++} elseif ($c -ne 13) {$breaks=0}
        $null=$request.Append([char]$c)
    }
    $lines=$request.ToString().Split("`r`n")
    if ($breaks -ne 2 -or $lines[0] -cnotmatch '^(GET|POST) (/(origin|mirror|error|interrupt)/(alpha|bravo)\.git/(info/refs\?service=git-upload-pack|git-upload-pack)) HTTP/1\.[01]$') {
        $Stream.Write($ascii.GetBytes("HTTP/1.1 404 Not Found`r`nContent-Length: 0`r`nConnection: close`r`n`r`n"))
        return
    }
    $method,$path,$variant,$name,$endpoint=$Matches[1],$Matches[2],$Matches[3],$Matches[4],$Matches[5]
    $get=$method -ceq 'GET'
    $length=0
    foreach ($line in $lines) {
        if ($line -match '^Content-Length: *([0-9]{1,6})$') { $length=[int]$Matches[1] }
        if ($line -match '^(Authorization|Cookie|Proxy-Authorization|Transfer-Encoding):') {throw 'Unexpected request header'}
    }
    if ($get -ne $endpoint.StartsWith('info/') -or $length -gt 65536 -or $get -ne ($length -eq 0)) {
        throw 'Unexpected smart HTTP request'
    }
    $data=[byte[]]::new($length)
    if ($length) { $Stream.ReadExactly($data,0,$length) }
    [Threading.Monitor]::Enter($State.SyncRoot)
    try {
        $State.Active++
        $State.Requests++
        $State.Peak=[Math]::Max($State.Peak,$State.Active)
        $State.Paths.Enqueue($path)
        if ($get) {$State.Get++} else {$State.Post++}
    } finally { [Threading.Monitor]::Exit($State.SyncRoot) }
    try {
        if ($Delay) { Start-Sleep -Milliseconds $Delay }
        if ($variant -eq 'error') {
            $Stream.Write($ascii.GetBytes("HTTP/1.1 503 Service Unavailable`r`nContent-Length: 0`r`nConnection: close`r`n`r`n"))
            return
        }
        if ($get) {
            $mime='application/x-git-upload-pack-advertisement'
            $refs=Invoke-BeFixtureGit $Git "$Root/$name" @('upload-pack','--stateless-rpc','--advertise-refs','.') $data
            $body=[byte[]]($ascii.GetBytes("001e# service=git-upload-pack`n0000")+$refs)
        } else {
            $mime='application/x-git-upload-pack-result'
            $body=Invoke-BeFixtureGit $Git "$Root/$name" @('upload-pack','--stateless-rpc','.') $data
        }
        $head="HTTP/1.1 200 OK`r`nContent-Type: $mime`r`nContent-Length: $($body.Length)`r`nConnection: close`r`n`r`n"
        $Stream.Write($ascii.GetBytes($head))
        $size=if (!$get -and $variant -eq 'interrupt') { [int]($body.Length/2) } else { $body.Length }
        $Stream.Write($body,0,$size)
    } finally {
        [Threading.Monitor]::Enter($State.SyncRoot)
        try { $State.Active-- } finally { [Threading.Monitor]::Exit($State.SyncRoot) }
    }
}
