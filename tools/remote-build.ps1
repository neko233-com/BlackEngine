#requires -Version 7.5
# BlackEngine built-in remote build service + CI worker + config/client shell entry.
# Protocol/auth/job validation live in pure Wang sources under src/tools/.
param(
    [ValidateSet('serve','config','submit','request','artifact')][string]$Mode = 'config',
    [string]$Config = '',
    [string]$Bind = '',
    [ValidateRange(1024,65535)][int]$Port = 0,
    [string]$Password = '',
    [string]$Token = '',
    [switch]$AllowLan,
    [int]$OwnerPid = 0,
    [ValidateRange(0,100000)][int]$MaxRequests = 0,
    [string]$Url = 'http://127.0.0.1:6571',
    [string]$Method = 'GET',
    [string]$Path = '/health',
    [string]$Body = '',
    [string]$Job = '',
    [string]$Out = '',
    [switch]$Quiet
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot
. "$root/scripts/guard.ps1"
$configPath = if ($Config) { [IO.Path]::GetFullPath($Config, (Get-Location).Path) } else { Join-Path $root '.be/remote-build.json' }
$defaultConfig = [ordered]@{
    format = 'be.remote-build/1'
    enabled = $false
    bind = '127.0.0.1'
    port = 6571
    password = 'root'
    token = ''
    allowLan = $false
}
function Read-RemoteConfig {
    if (![IO.File]::Exists($configPath)) {
        return $defaultConfig
    }
    $raw = Get-Content -LiteralPath $configPath -Raw | ConvertFrom-Json -AsHashtable -DateKind String
    if ([string]$raw.format -cne 'be.remote-build/1') { throw 'Invalid remote-build config format' }
    return $raw
}
function Get-BeFreePort {
    $listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0)
    $listener.Start()
    $port = [int](($listener.LocalEndpoint)).Port
    $listener.Stop()
    return $port
}
function Build-WangTool([string]$Entry, [string]$Name) {
    $wang = Get-Wang
    return Invoke-BeBuildBin -Wang $wang -Root $root -Entry $Entry `
        -OutDir (Join-Path $root "build/be-tools/$Name") `
        -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300 -SlotWaitSeconds 30 -RequireOwnership
}
function Invoke-WangClient([hashtable]$Cfg, [string]$HttpMethod, [string]$HttpPath, [string]$HttpBody) {
    $bin = Build-WangTool 'src/tools/RemoteBuildClient.wang' 'remote-client'
    $args = @('--url', $Url, '--method', $HttpMethod, '--path', $HttpPath)
    if ($Cfg.ContainsKey('password') -and [string]$Cfg.password) { $args += @('--password', [string]$Cfg.password) }
    if ($Cfg.ContainsKey('token') -and [string]$Cfg.token) { $args += @('--token', [string]$Cfg.token) }
    if ($HttpBody) { $args += @('--body', $HttpBody) }
    Push-Location -LiteralPath $root
    try { Invoke-BeProcess $bin.Exe.FullName $args 120 -SlotWaitSeconds 30 }
    finally { Pop-Location }
}

switch ($Mode) {
    'config' {
        $cfg = Read-RemoteConfig
        if ($Password) {
            if ($Password.Contains(':') -or $Password.Length -gt 128) { throw 'Invalid password' }
            $cfg.password = $Password
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($configPath))
            [IO.File]::WriteAllText($configPath, ($cfg | ConvertTo-Json -Compress) + "`n", [Text.UTF8Encoding]::new($false))
        }
        $safe = [ordered]@{
            ok = $true; format = 'be.remote-build/1'; path = $configPath
            enabled = [bool]$cfg.enabled; bind = [string]$cfg.bind; port = [int]$cfg.port
            allowLan = [bool]$cfg.allowLan; passwordConfigured = ($Password -ne '')
            defaultPasswordWarning = ([string]$cfg.password -eq 'root')
            tokenConfigured = ([string]$cfg.token -ne '')
        }
        $safe | ConvertTo-Json -Compress
        return
    }
    'request' {
        $cfg = Read-RemoteConfig
        Invoke-WangClient $cfg $Method $Path $Body
        return
    }
    'submit' {
        $cfg = Read-RemoteConfig
        if (!$Body) {
            $payload = [ordered]@{ action = 'plan'; target = 'windows-x64' }
            if ($Job) { $payload = Get-Content -LiteralPath $Job -Raw | ConvertFrom-Json -AsHashtable }
            $Body = $payload | ConvertTo-Json -Compress
        }
        $line = Invoke-WangClient $cfg 'POST' '/jobs' $Body
        $res = $line | ConvertFrom-Json -DateKind String
        if ($res.status -ne 202) { throw "Remote submit rejected: $line" }
        $accepted = $res.body | ConvertFrom-Json -DateKind String
        $accepted | ConvertTo-Json -Compress
        return
    }
    'artifact' {
        $cfg = Read-RemoteConfig
        if (!$Job -or !$Out) { throw 'Usage: remote-build -Mode artifact -Job ID -Out FILE' }
        if ($Job -cnotmatch '^[0-9]+-[0-9]+$') { throw 'Invalid job id' }
        $dest = [IO.Path]::GetFullPath($Out, (Get-Location).Path)
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))
        $headers = @{}
        if ([string]$cfg.password) { $headers['Authorization'] = 'Basic ' + [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes('root:' + $cfg.password)) }
        if ([string]$cfg.token) { $headers['X-Build-Token'] = [string]$cfg.token }
        $uri = $Url.TrimEnd('/') + "/jobs/$Job/artifact"
        Invoke-WebRequest -Uri $uri -Headers $headers -OutFile $dest -TimeoutSec 600 -UseBasicParsing
        [ordered]@{ ok = $true; id = $Job; path = $dest; sha256 = (Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash.ToLowerInvariant() } | ConvertTo-Json -Compress
        return
    }
    'serve' {
        $cfg = Read-RemoteConfig
        # A legacy editor may have generated 0.0.0.0 with allowLan=true.
        # Never inherit that exposure implicitly.
        $cfg.bind = if ($Bind) { $Bind } else { '127.0.0.1' }
        if ($Port -gt 0) { $cfg.port = $Port }
        if ($Password) { $cfg.password = $Password }
        if ($Token) { $cfg.token = $Token }
        if ($AllowLan) { $cfg.allowLan = $true }
        if ($cfg.enabled -ne $true -and !($Bind -or $Port -or $Password)) {
            [ordered]@{ ok = $true; disabled = $true; config = $configPath } | ConvertTo-Json -Compress
            return
        }
        $bindHost = [string]$cfg.bind
        $portNum = [int]$cfg.port
        $loopback = $bindHost -in @('127.0.0.1','::1','localhost')
        if (!$loopback -and (!$AllowLan -or !$cfg.password -or $cfg.password -eq 'root')) {
            throw 'Non-loopback bind requires explicit -AllowLan and a non-default password'
        }
        if ([string]$cfg.password -eq 'root' -and !$Quiet) {
            [Console]::Error.WriteLine('WARNING: BlackEngine remote build default password "root" is active; configure a custom password in .be/remote-build.json for LAN use.')
        }
        $server = Build-WangTool 'src/tools/RemoteBuildServer.wang' 'remote-server'
        $jobsRoot = Join-Path $root '.be/remote-build/jobs'
        [void][IO.Directory]::CreateDirectory($jobsRoot)
        $run = New-BeRunCache
        $serverProc = $null
        $artifactProc = $null
        $worker = $null
        try {
            $artifactPort = Get-BeFreePort
            $artifactToken = [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(16))
            $pwshHost = Join-Path $PSHOME $(if ($IsWindows) { 'pwsh.exe' } else { 'pwsh' })
            $artPsi = [Diagnostics.ProcessStartInfo]::new($pwshHost)
            foreach ($a in '-NoProfile','-NonInteractive','-File',(Join-Path $root 'tools/remote-build-artifact.ps1'),
                '-Port',"$artifactPort",'-Token',$artifactToken,'-JobsRoot',$jobsRoot,'-Bind',$bindHost) {
                $artPsi.ArgumentList.Add($a)
            }
            $artPsi.WorkingDirectory = $root
            $artPsi.RedirectStandardOutput = $true
            $artPsi.RedirectStandardError = $true
            $artPsi.UseShellExecute = $false
            if ($IsWindows) { $artPsi.CreateNoWindow = $true }
            $artifactProc = [Diagnostics.Process]::Start($artPsi)
            $artReady = $artifactProc.StandardOutput.ReadLineAsync()
            $artDeadline = [DateTime]::UtcNow.AddSeconds(20)
            while (!$artReady.IsCompleted -and !$artifactProc.HasExited -and [DateTime]::UtcNow -lt $artDeadline) {
                Start-Sleep -Milliseconds 100
            }
            if (!$artReady.IsCompleted -or $artReady.GetAwaiter().GetResult() -notlike 'Artifact server ready:*') {
                throw 'Binary artifact server failed to start'
            }
            $outLog = Join-Path $run.FullName 'server.out.log'
            $errLog = Join-Path $run.FullName 'server.err.log'
            $svcArgs = [Collections.Generic.List[string]]::new()
            $svcArgs.Add('--root'); $svcArgs.Add($root)
            $svcArgs.Add('--config'); $svcArgs.Add($configPath)
            $svcArgs.Add('--bind'); $svcArgs.Add($bindHost)
            $svcArgs.Add('--port'); $svcArgs.Add("$portNum")
            $svcArgs.Add('--password'); $svcArgs.Add([string]$cfg.password)
            if (!$loopback) { $svcArgs.Add('--allow-lan'); $svcArgs.Add('true') }
            $svcArgs.Add('--artifact-port'); $svcArgs.Add("$artifactPort")
            $svcArgs.Add('--artifact-token'); $svcArgs.Add($artifactToken)
            if ($MaxRequests -gt 0) { $svcArgs.Add('--max-requests'); $svcArgs.Add("$MaxRequests") }
            $psi = [Diagnostics.ProcessStartInfo]::new($server.Exe.FullName)
            foreach ($a in $svcArgs) { $psi.ArgumentList.Add($a) }
            $psi.WorkingDirectory = $root
            $psi.RedirectStandardOutput = $true
            $psi.RedirectStandardError = $true
            $psi.UseShellExecute = $false
            if ($IsWindows) { $psi.CreateNoWindow = $true }
            $serverProc = [Diagnostics.Process]::Start($psi)
            $outTask = $serverProc.StandardOutput.ReadLineAsync()
            $errTask = $serverProc.StandardError.ReadLineAsync()
            [IO.File]::WriteAllText($outLog, '')
            [IO.File]::WriteAllText($errLog, '')
            $ready = ''
            $deadline = [DateTime]::UtcNow.AddSeconds(30)
            while ([DateTime]::UtcNow -lt $deadline -and !$serverProc.HasExited) {
                if ($outTask.IsCompleted) {
                    $line = $outTask.GetAwaiter().GetResult()
                    if ($null -eq $line) { break }
                    [IO.File]::AppendAllText($outLog, $line + "`n")
                    if ($line.StartsWith('Remote build ready:')) { $ready = $line; break }
                    $outTask = $serverProc.StandardOutput.ReadLineAsync()
                }
                if ($errTask.IsCompleted) {
                    $eline = $errTask.GetAwaiter().GetResult()
                    if ($null -ne $eline) { [IO.File]::AppendAllText($errLog, $eline + "`n") }
                    $errTask = $serverProc.StandardError.ReadLineAsync()
                }
                Start-Sleep -Milliseconds 100
            }
            if (!$ready) {
                $tail = if ([IO.File]::Exists($errLog)) { Get-Content -LiteralPath $errLog -Tail 8 -ErrorAction SilentlyContinue } else { @() }
                throw "Remote build server failed to start: $($tail -join '; ')"
            }
            $ready
            $worker = Start-ThreadJob -ScriptBlock {
                param($Root, $JobsRoot, $MaxReq)
                $ErrorActionPreference = 'Stop'
                $seen = [Collections.Generic.HashSet[string]]::new()
                while ($true) {
                    $statuses = Get-ChildItem -LiteralPath $JobsRoot -Directory -ErrorAction SilentlyContinue |
                        ForEach-Object {
                            $file = Join-Path $_.FullName 'status.json'
                            if ([IO.File]::Exists($file)) { [pscustomobject]@{ Dir = $_; Text = [IO.File]::ReadAllText($file) } }
                        }
                    foreach ($item in $statuses) {
                        if ($item.Text -notmatch '"status"\s*:\s*"queued"') { continue }
                        $key = $item.Dir.Name
                        if ($seen.Contains($key)) { continue }
                        [void]$seen.Add($key)
                        $statusPath = Join-Path $item.Dir.FullName 'status.json'
                        $running = $item.Text.Replace('"status":"queued"', '"status":"running"')
                        [IO.File]::WriteAllText($statusPath, $running, [Text.UTF8Encoding]::new($false))
                        try {
                            & "$Root/tools/be-build.ps1" -Job $item.Dir.FullName | Out-Null
                        } catch {
                            $msg = $_.Exception.Message.Replace('"', ' ').Replace("`n", ' ')
                            if ($msg.Length -gt 400) { $msg = $msg.Substring(0, 400) }
                            $fail = '{' + '"format":"be.remote-build/1","id":"' + $key + '","status":"failed","code":4,"message":"' + $msg + '","sha256":"","artifact":""' + '}'
                            [IO.File]::WriteAllText($statusPath, $fail, [Text.UTF8Encoding]::new($false))
                        }
                        if ($MaxReq -gt 0 -and $seen.Count -ge $MaxReq) { return }
                    }
                    Start-Sleep -Milliseconds 400
                }
            } -ArgumentList $root, $jobsRoot, $MaxRequests
            while (!$serverProc.HasExited) {
                if ($OwnerPid -gt 0) {
                    try { $owner = Get-Process -Id $OwnerPid -ErrorAction Stop }
                    catch { break }
                }
                Start-Sleep -Milliseconds 500
            }
        } finally {
            if ($worker) { Stop-Job $worker -ErrorAction SilentlyContinue; Remove-Job $worker -Force -ErrorAction SilentlyContinue }
            if ($serverProc -and !$serverProc.HasExited) {
                try { $serverProc.Kill($true); [void]$serverProc.WaitForExit(5000) } catch {}
            }
            if ($serverProc) { $serverProc.Dispose() }
            if ($artifactProc -and !$artifactProc.HasExited) {
                try { $artifactProc.Kill($true); [void]$artifactProc.WaitForExit(5000) } catch {}
            }
            if ($artifactProc) { $artifactProc.Dispose() }
            Close-BeRunCache $run
        }
    }
}
