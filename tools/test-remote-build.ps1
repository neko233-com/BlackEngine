#requires -Version 7.5
# Headless loopback integration test for the built-in remote build service.
# Never binds non-loopback interfaces and never modifies user projects.
param([switch]$FullPack)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot
. "$root/scripts/guard.ps1"

function Get-FreePort {
    $listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0)
    $listener.Start()
    $port = [int](($listener.LocalEndpoint)).Port
    $listener.Stop()
    return $port
}
function Invoke-Remote([string]$Uri, [string]$Method, [string]$Auth, [string]$Body) {
    $headers = @{}
    if ($Auth) { $headers['Authorization'] = $Auth }
    if ($Body) { $headers['Content-Type'] = 'application/json' }
    try {
        $resp = Invoke-WebRequest -Uri $Uri -Method $Method -Headers $headers -Body $Body `
            -TimeoutSec 30 -UseBasicParsing -SkipHttpErrorCheck
        return [pscustomobject]@{ Status = [int]$resp.StatusCode; Body = [string]$resp.Content }
    } catch {
        $code = if ($_.Exception.Response) { [int]$_.Exception.Response.StatusCode } else { 0 }
        return [pscustomobject]@{ Status = $code; Body = $_.Exception.Message }
    }
}
function Assert-True([bool]$Ok, [string]$Message) {
    if (!$Ok) { throw "FAIL: $Message" }
}

$port = Get-FreePort
$base = "http://127.0.0.1:$port"
$run = New-BeRunCache
$serverProc = $null
$ownerProc = $null
try {
    $cfgPath = Join-Path $run.FullName 'remote-build.json'
    # Inspecting the optional service must neither create a config nor serve.
    $launcher=Get-Content -LiteralPath "$root/scripts/editor.ps1" -Raw
    Assert-True ($launcher -notmatch 'Start-BeRemoteBuild|remote-build\.ps1|config-worker\.ps1|RemoteBuildServer\.wang') 'Editor must never host a build queue'
    $defaults=& "$root/tools/remote-build.ps1" -Config $cfgPath | ConvertFrom-Json
    Assert-True (!$defaults.enabled -and !$defaults.allowLan -and $defaults.bind -ceq '127.0.0.1' -and ![IO.Path]::Exists($cfgPath)) 'Read-only local defaults'
    $idle=& "$root/tools/remote-build.ps1" -Mode serve -Config $cfgPath | ConvertFrom-Json
    Assert-True ($idle.disabled -and ![IO.Path]::Exists($cfgPath)) 'Fresh config should stay disabled'
    [IO.File]::WriteAllText($cfgPath, (@{
        format = 'be.remote-build/1'; enabled = $true; bind = '127.0.0.1'; port = $port
        password = 'root'; token = 'ci-secret'; allowLan = $false
    } | ConvertTo-Json -Compress), [Text.UTF8Encoding]::new($false))
    # Start a long-lived owner PID for lifecycle verification.
    $pwsh = Join-Path $PSHOME $(if ($IsWindows) { 'pwsh.exe' } else { 'pwsh' })
    $ownerProc = Start-Process -FilePath $pwsh -ArgumentList '-NoProfile','-NonInteractive','-Command','Start-Sleep -Seconds 600' -PassThru
    $psi = [Diagnostics.ProcessStartInfo]::new($pwsh)
    foreach ($a in '-NoProfile','-NonInteractive','-File',(Join-Path $root 'tools/remote-build.ps1'),
        '-Mode','serve','-Config',$cfgPath,'-OwnerPid',"$($ownerProc.Id)",'-Quiet') {
        $psi.ArgumentList.Add($a)
    }
    $psi.WorkingDirectory = $root
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.UseShellExecute = $false
    if ($IsWindows) { $psi.CreateNoWindow = $true }
    $serverProc = [Diagnostics.Process]::Start($psi)
    $readyTask = $serverProc.StandardOutput.ReadLineAsync()
    $deadline = [DateTime]::UtcNow.AddSeconds(90)
    $ready = ''
    while ([DateTime]::UtcNow -lt $deadline -and !$readyTask.IsCompleted -and !$serverProc.HasExited) {
        Start-Sleep -Milliseconds 100
    }
    if ($readyTask.IsCompleted) { $ready = [string]$readyTask.GetAwaiter().GetResult() }
    Assert-True ($ready -like 'Remote build ready:*') "service readiness: $ready"

    $basic = 'Basic ' + [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes('root:root'))
    $wrong = 'Basic ' + [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes('root:bad'))

    $health = Invoke-Remote "$base/health" 'GET' '' ''
    Assert-True ($health.Status -eq 200 -and $health.Body.Contains('be.remote-build/1')) 'GET /health'

    $unauth = Invoke-Remote "$base/info" 'GET' '' ''
    Assert-True ($unauth.Status -eq 401) "unauthenticated /info expected 401 got $($unauth.Status)"

    $bad = Invoke-Remote "$base/info" 'GET' $wrong ''
    Assert-True ($bad.Status -eq 401) "wrong password expected 401 got $($bad.Status)"

    $info = Invoke-Remote "$base/info" 'GET' $basic ''
    Assert-True ($info.Status -eq 200 -and $info.Body.Contains('"ok":true')) 'authenticated /info'

    $tokenInfo = Invoke-WebRequest -Uri "$base/info" -Headers @{ 'X-Build-Token' = 'ci-secret' } -UseBasicParsing
    Assert-True ($tokenInfo.StatusCode -eq 200) 'X-Build-Token auth'

    $invalid = Invoke-Remote "$base/jobs" 'POST' $basic '{"action":"exec","script":"evil.ps1"}'
    Assert-True ($invalid.Status -eq 400) "malicious job expected 400 got $($invalid.Status)"

    $traversal = Invoke-Remote "$base/../etc/passwd" 'GET' $basic ''
    Assert-True ($traversal.Status -in 400,404) 'path traversal rejection'

    $action = if ($FullPack) { 'pack' } else { 'plan' }
    $body = "{`"action`":`"$action`",`"target`":`"macos-arm64`"}"
    $submit = Invoke-Remote "$base/jobs" 'POST' $basic $body
    Assert-True ($submit.Status -eq 202) "POST /jobs expected 202 got $($submit.Status): $($submit.Body)"
    $accepted = $submit.Body | ConvertFrom-Json -DateKind String
    $id = [string]$accepted.id
    Assert-True ($id -cmatch '^[0-9]+-[0-9]+$') "job id format: $id"

    $status = $null
    $until = [DateTime]::UtcNow.AddSeconds(540)
    while ([DateTime]::UtcNow -lt $until) {
        $poll = Invoke-Remote "$base/jobs/$id" 'GET' $basic ''
        if ($poll.Status -eq 200) {
            $status = $poll.Body | ConvertFrom-Json -DateKind String
            if ($status.status -in 'succeeded','failed') { break }
        }
        Start-Sleep -Milliseconds 500
    }
    Assert-True ($null -ne $status -and $status.status -eq 'succeeded') "job status: $($status | ConvertTo-Json -Compress)"
    $log = Invoke-Remote "$base/jobs/$id/log" 'GET' $basic ''
    $expectedToken = if ($FullPack) { 'blackengine-0.4.12-macos-arm64.zip' } else { 'be.pack/1' }
    Assert-True ($log.Status -eq 200 -and $log.Body.Contains($expectedToken)) 'job log readback'
    if ($FullPack) {
        $artifactPath = Join-Path $run.FullName 'artifact.zip'
        Invoke-WebRequest -Uri "$base/jobs/$id/artifact" -Headers @{ 'Authorization' = $basic } `
            -OutFile $artifactPath -TimeoutSec 300 -UseBasicParsing
        $sha = (Get-FileHash -LiteralPath $artifactPath -Algorithm SHA256).Hash.ToLowerInvariant()
        Assert-True ($sha -eq $status.sha256) "artifact sha256 $sha vs $($status.sha256)"
    }

    # Owner exit must stop the service and release the port.
    Stop-Process -Id $ownerProc.Id -Force -ErrorAction SilentlyContinue
    $until = [DateTime]::UtcNow.AddSeconds(30)
    while (!$serverProc.HasExited -and [DateTime]::UtcNow -lt $until) { Start-Sleep -Milliseconds 200 }
    Assert-True $serverProc.HasExited 'owner exit stops service'
    $probe = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, $port)
    try { $probe.Start(); $probe.Stop() } catch { throw "FAIL: port $port not released" }

    [ordered]@{
        ok = $true; format = 'be.test.remote-build/1'; port = $port; fullPack = [bool]$FullPack
        checks = @('health','auth','basic','token','allowlist','traversal','job','log','owner-release')
        jobId = $id
    } | ConvertTo-Json -Compress
} finally {
    if ($serverProc -and !$serverProc.HasExited) { try { $serverProc.Kill($true) } catch {} }
    if ($serverProc) { $serverProc.Dispose() }
    if ($ownerProc -and !$ownerProc.HasExited) { Stop-Process -Id $ownerProc.Id -Force -ErrorAction SilentlyContinue }
    Close-BeRunCache $run
}
