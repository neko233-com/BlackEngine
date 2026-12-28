#requires -Version 7.5
# Headless loopback GitHub-release mock test for be update check / install / rollback.
param()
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
function Assert-True([bool]$Ok, [string]$Message) {
    if (!$Ok) { throw "FAIL: $Message" }
}
function Invoke-Update([hashtable]$Options) {
    $lines = @()
    $code = 0
    try {
        $lines = @(& "$root/tools/be-build.ps1" @Options 2>&1)
        try { $code = [int]$global:LASTEXITCODE } catch { $code = 0 }
    } catch {
        $code = 2
        $lines = @($_.Exception.Message)
    }
    $jsonLines = @($lines | Where-Object { [string]$_ -match '^\s*\{.*"format"' })
    $text = [string]($(if ($jsonLines.Count) { $jsonLines | Select-Object -Last 1 } else { $lines | Select-Object -Last 1 }))
    if ($text.TrimStart().StartsWith('{')) {
        try {
            $parsed = $text | ConvertFrom-Json -DateKind String
            if ($null -ne $parsed.code) { $code = [int]$parsed.code }
        } catch {}
    }
    return [pscustomobject]@{ Code = $code; Line = $text; All = ($lines -join ' | ') }
}

$port = Get-FreePort
$run = New-BeRunCache
$mockProc = $null
try {
    $target = if ($IsWindows) { 'windows-x64' } elseif ($IsMacOS) { 'macos-arm64' } else { 'linux-x64' }
    # Source under test is the current 0.4.13 build; mock a future 0.4.14 release.
    $version = '0.4.14'
    $asset = "blackengine-$version-$target.zip"
    $zipPath = Join-Path $run.FullName $asset
    $payloadDir = Join-Path $run.FullName 'payload'
    [void][IO.Directory]::CreateDirectory($payloadDir)
    [IO.File]::WriteAllText((Join-Path $payloadDir 'version.txt'), "$version`n", [Text.UTF8Encoding]::new($false))
    [void][IO.Directory]::CreateDirectory((Join-Path $payloadDir 'bin'))
    [IO.File]::WriteAllText((Join-Path $payloadDir 'bin/hello.txt'), "updated`n", [Text.UTF8Encoding]::new($false))
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::CreateFromDirectory($payloadDir, $zipPath, [IO.Compression.CompressionLevel]::Optimal, $false)
    $sha = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash.ToLowerInvariant()
    $sums = "$sha  $asset`n"
    $releaseJson = @{
        tag_name = "v$version"
        assets = @(@{ name = $asset; browser_download_url = "http://127.0.0.1:$port/asset.zip"; digest = "sha256:$sha" })
    } | ConvertTo-Json -Compress -Depth 6
    $badJson = $releaseJson.Replace($sha, ('0' * 64))
    $stateFile = Join-Path $run.FullName 'mock-state.txt'
    [IO.File]::WriteAllText($stateFile, 'good', [Text.UTF8Encoding]::new($false))
    $configFile = Join-Path $run.FullName 'mock-config.json'
    @{
        Port = $port; Zip = $zipPath; Release = $releaseJson; Bad = $badJson
        Sums = $sums; State = $stateFile
    } | ConvertTo-Json -Compress -Depth 4 | Set-Content -LiteralPath $configFile -Encoding utf8

    # Run the mock API in its own process: spawning guarded children from a
    # multithreaded pwsh host can deadlock on macOS fork/exec.
    $mockScript = Join-Path $run.FullName 'mock-api.ps1'
    @'
param([string]$Config)
$ErrorActionPreference='Stop'
$c=Get-Content -LiteralPath $Config -Raw | ConvertFrom-Json
$listener=[Net.HttpListener]::new()
$listener.Prefixes.Add("http://127.0.0.1:$($c.Port)/")
$listener.Start()
[IO.File]::WriteAllText((Join-Path ([IO.Path]::GetDirectoryName($c.State)) 'ready'), '1')
while ($listener.IsListening) {
    try { $ctx=$listener.GetContext() } catch { break }
    try {
        $path=$ctx.Request.Url.AbsolutePath
        if ($path -eq '/asset.zip') { $body=[IO.File]::ReadAllBytes($c.Zip) }
        elseif ($path -match '/releases/latest|/releases/tags/') {
            $text=if ([IO.File]::ReadAllText($c.State).Trim() -eq 'bad') { $c.Bad } else { $c.Release }
            $body=[Text.Encoding]::UTF8.GetBytes($text)
        } elseif ($path -match 'SHA256SUMS') { $body=[Text.Encoding]::UTF8.GetBytes($c.Sums) }
        else { $ctx.Response.StatusCode=404; $body=[Text.Encoding]::UTF8.GetBytes('{}') }
        $ctx.Response.ContentLength64=$body.Length
        $ctx.Response.OutputStream.Write($body,0,$body.Length)
    } finally { $ctx.Response.Close() }
}
'@ | Set-Content -LiteralPath $mockScript -Encoding utf8
    $pwsh = Join-Path $PSHOME $(if ($IsWindows) { 'pwsh.exe' } else { 'pwsh' })
    $mockProc = Start-Process -FilePath $pwsh -ArgumentList @('-NoProfile','-NonInteractive','-File',$mockScript,'-Config',$configFile) -PassThru
    $readyFile = Join-Path $run.FullName 'ready'
    $until = [DateTime]::UtcNow.AddSeconds(20)
    while (!(Test-Path -LiteralPath $readyFile) -and [DateTime]::UtcNow -lt $until) { Start-Sleep -Milliseconds 100 }
    Assert-True (Test-Path -LiteralPath $readyFile) 'mock API ready'

    $api = "http://127.0.0.1:$port/releases"
    $check = Invoke-Update @{ Action='check'; Api="$api/latest"; ReleaseBase=$api }
    Assert-True ($check.Code -eq 0) "check exit: $($check.Line)"
    $checkJson = $check.Line | ConvertFrom-Json -DateKind String
    Assert-True ($checkJson.updateAvailable -eq $true -and $checkJson.target -eq $target -and $checkJson.sha256 -eq $sha) "check json: $($check.All)"
    Assert-True ($checkJson.asset -eq $asset) 'check asset route'

    $dry = Invoke-Update @{ Action='latest'; DryRun=$true; Api="$api/latest"; ReleaseBase=$api }
    Assert-True ($dry.Code -eq 0 -and $dry.Line.Contains('"dryRun":true')) "dry-run: $($dry.All)"

    $install = Join-Path $run.FullName 'installed'
    [void][IO.Directory]::CreateDirectory($install)
    [IO.File]::WriteAllText((Join-Path $install 'version.txt'), "0.4.13`n", [Text.UTF8Encoding]::new($false))
    $apply = Invoke-Update @{ Action='latest'; InstallRoot=$install; Api="$api/latest"; ReleaseBase=$api }
    Assert-True ($apply.Code -eq 0) "install exit: $($apply.All)"
    Assert-True ((Get-Content -LiteralPath (Join-Path $install 'version.txt') -Raw).Trim() -eq $version) 'installed version'
    $meta = Get-Content -LiteralPath (Join-Path $install '.be-update.json') -Raw | ConvertFrom-Json -DateKind String
    Assert-True ($meta.version -eq $version -and $meta.previous -eq '0.4.13') 'install metadata'

    $rollback = Invoke-Update @{ Action='rollback'; InstallRoot=$install; Api="$api/latest"; ReleaseBase=$api }
    Assert-True ($rollback.Code -eq 0 -and $rollback.Line.Contains('"offline":true')) "rollback exit: $($rollback.Line)"
    Assert-True ((Get-Content -LiteralPath (Join-Path $install 'version.txt') -Raw).Trim() -eq '0.4.13') 'rolled back version'

    [IO.File]::WriteAllText($stateFile, 'bad', [Text.UTF8Encoding]::new($false))
    $bad = Invoke-Update @{ Action='latest'; InstallRoot=$install; Api="$api/latest"; ReleaseBase=$api }
    Assert-True ($bad.Code -eq 5) "hash mismatch expected exit 5, got $($bad.Code): $($bad.Line)"
    Assert-True ((Get-Content -LiteralPath (Join-Path $install 'version.txt') -Raw).Trim() -eq '0.4.13') 'install untouched on mismatch'

    [ordered]@{
        ok = $true; format = 'be.test.self-update/1'; target = $target; sha256 = $sha
        checks = @('check','dry-run','install','rollback-offline','hash-mismatch')
    } | ConvertTo-Json -Compress
} finally {
    if ($mockProc -and !$mockProc.HasExited) { Stop-Process -Id $mockProc.Id -Force -ErrorAction SilentlyContinue }
    if ($mockProc) { $mockProc.Dispose() }
    Close-BeRunCache $run
}
