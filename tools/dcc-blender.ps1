#requires -Version 7.7
# Optional Blender MCP bridge CLI. Never bundles Blender or model assets;
# large 3D modeling is delegated to vbuilder or the user's own Blender MCP.
[CmdletBinding()]
param(
    [ValidateSet('detect','install','start','status','export','check')][string]$Action = 'detect',
    [string]$InstallDir = '',
    [string]$LocalCopy = '',
    [string]$Project = '',
    [string]$Target = '',
    [string]$Endpoint = '',
    [string]$ExpectedSha256 = '',
    [switch]$Offline,
    [ValidateRange(1, 120)][int]$TimeoutSeconds = 20
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Emit([object]$Value) {
    Write-Output (ConvertTo-Json -Compress -Depth 8 -InputObject $Value)
}

function Blocked([string]$Reason, [string]$ActionName) {
    return [pscustomobject]@{
        ok = $false; status = 'blocked'; action = $ActionName
        reason = '[blocked] ' + $Reason
        hardwareVerified = $false; modelSuccess = $false
    }
}

function Assert-NoLink([string]$Path, [string]$StopAt = '') {
    $cursor = [IO.Path]::GetFullPath($Path)
    $stop = if ($StopAt) { [IO.Path]::GetFullPath($StopAt).TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar) } else { '' }
    while ($cursor) {
        $item = Get-Item -LiteralPath $cursor -Force -ErrorAction SilentlyContinue
        if ($item -and (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $item.LinkType)) {
            throw "linked path refused: $cursor"
        }
        if ($stop -and [StringComparer]::Ordinal.Equals($cursor.TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar), $stop)) { break }
        $parent = [IO.Path]::GetDirectoryName($cursor.TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar))
        if (!$parent -or $parent -eq $cursor) { break }
        $cursor = $parent
    }
}

function Test-LocalUrl([string]$Url) {
    if ([string]::IsNullOrWhiteSpace($Url)) { return $false }
    $uri = $null
    if (![Uri]::TryCreate($Url, [UriKind]::Absolute, [ref]$uri)) { return $false }
    if ($uri.Scheme -cne 'http' -or $uri.UserInfo -or $uri.Host -notin @('127.0.0.1','localhost','::1','[::1]')) { return $false }
    return $uri.Port -gt 0 -and $uri.Port -le 65535
}

function Get-Endpoint {
    $url = if ($Endpoint) { $Endpoint } else { "$env:BE_BLENDER_MCP_URL" }
    return $url.Trim()
}

function Get-LocalCopy {
    $p = if ($LocalCopy) { $LocalCopy } else { "$env:BE_AI_LOCAL_COPY" }
    return $p.Trim()
}

function Invoke-BeMirrorDownload {
    param([string]$Url, [string]$OutFile, [int]$Timeout)
    $helper = Join-Path $PSScriptRoot 'github-mirror.ps1'
    if (![IO.File]::Exists($helper)) {
        throw 'tools/github-mirror.ps1 missing; GitHub access refused (no bypass)'
    }
    $raw = & $helper -Action Download -Url $Url -OutFile $OutFile -TimeoutSeconds $Timeout
    $report = $raw | ConvertFrom-Json
    if (!$report.ok -or !$report.bytes -or $report.bytes -le 0) { throw 'mirror helper download did not report success' }
    return $report
}

function Test-RpcEnvelope([object]$Packet) {
    if ($null -eq $Packet -or $Packet -isnot [pscustomobject]) { return $false }
    $names = @($Packet.PSObject.Properties.Name)
    if ('jsonrpc' -notin $names -or 'id' -notin $names) { return $false }
    if ($Packet.jsonrpc -cne '2.0') { return $false }
    if ($Packet.id -isnot [string] -and $Packet.id -isnot [int] -and $Packet.id -isnot [long]) { return $false }
    $hasResult = 'result' -in $names
    $hasError = 'error' -in $names
    $hasMethod = 'method' -in $names
    if ($hasResult -and $hasError) { return $false }
    if ($hasMethod) { return !$hasResult -and !$hasError -and $Packet.method -is [string] }
    if (!$hasResult -and !$hasError) { return $false }
    if ($hasError) {
        if ($Packet.error -isnot [pscustomobject]) { return $false }
        $en = @($Packet.error.PSObject.Properties.Name)
        return ('code' -in $en) -and ('message' -in $en)
    }
    return $true
}

function New-Rpc([string]$Method, [object]$Params) {
    return [ordered]@{ jsonrpc = '2.0'; id = 'be-blender-1'; method = $Method; params = $Params }
}

function Invoke-LocalHttp([string]$Url, [string]$Method, [object]$Params, [int]$Timeout) {
    if (!(Test-LocalUrl $Url)) { throw '[blocked] non-local endpoint refused' }
    $body = ConvertTo-Json -Compress -Depth 8 -InputObject (New-Rpc $Method $Params)
    $response = Invoke-WebRequest -Uri $Url -Method Post -ContentType 'application/json' -Body $body -TimeoutSec $Timeout -UseBasicParsing
    $packet = $response.Content | ConvertFrom-Json
    if (!(Test-RpcEnvelope $packet)) { throw 'endpoint returned invalid JSON-RPC envelope' }
    return $packet
}

function Invoke-LocalStdio([string]$Method, [object]$Params, [int]$Timeout) {
    $exe = "$env:BE_BLENDER_MCP_CMD"
    if (!$exe -or ![IO.Path]::IsPathRooted($exe)) { throw '[blocked] endpoint not configured' }
    $exeParent = [IO.Path]::GetDirectoryName($exe)
    Assert-NoLink $exe $exeParent
    if (![IO.File]::Exists($exe)) { throw '[blocked] blender MCP stdio executable missing' }
    $argsText = "$env:BE_BLENDER_MCP_ARGS"
    $psi = [Diagnostics.ProcessStartInfo]::new($exe)
    $psi.UseShellExecute = $false
    $psi.RedirectStandardInput = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    if ($argsText) { foreach ($a in $argsText.Split(' ', [StringSplitOptions]::RemoveEmptyEntries)) { $psi.ArgumentList.Add($a) } }
    $proc = $null
    try {
        $proc = [Diagnostics.Process]::Start($psi)
        $line = ConvertTo-Json -Compress -Depth 8 -InputObject (New-Rpc $Method $Params)
        $proc.StandardInput.WriteLine($line)
        $proc.StandardInput.Flush()
        $read = $proc.StandardOutput.ReadLineAsync()
        if (!$read.Wait($Timeout * 1000)) { throw 'stdio timed out' }
        $packet = $read.GetAwaiter().GetResult() | ConvertFrom-Json
        if (!(Test-RpcEnvelope $packet)) { throw 'stdio returned invalid JSON-RPC envelope' }
        return $packet
    } finally {
        if ($proc) {
            if (!$proc.HasExited) { try { $proc.Kill($true) } catch {} }
            $proc.Dispose()
        }
    }
}

function Invoke-Mcp([string]$Method, [object]$Params) {
    $url = Get-Endpoint
    if ($url) {
        if (!(Test-LocalUrl $url)) { throw '[blocked] non-local endpoint refused' }
        return Invoke-LocalHttp $url $Method $Params $TimeoutSeconds
    }
    return Invoke-LocalStdio $Method $Params $TimeoutSeconds
}

function Test-AssetTarget([string]$Project, [string]$Target) {
    if (!$Project -or -not [IO.Path]::IsPathRooted($Project)) { throw '-Project must be an absolute path' }
    if (!$Target -or $Target.Contains('\') -or $Target.Contains('//') -or $Target.StartsWith('/') -or
        $Target.EndsWith('/') -or $Target.Contains('..') -or $Target.Contains(':') -or
        $Target.Contains('*') -or $Target.Contains('?') -or $Target.Contains('<') -or $Target.Contains('>')) {
        throw 'target path refused (traversal or illegal characters)'
    }
    $lower = $Target.ToLowerInvariant()
    if (!$lower.StartsWith('assets/') -or (!$lower.EndsWith('.glb') -and !$lower.EndsWith('.gltf'))) {
        throw 'target must be a GLB/GLTF inside project assets/'
    }
    $root = [IO.Path]::GetFullPath($Project).TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar)
    $assets = Join-Path $root 'assets'
    Assert-NoLink $root $root
    $resolved = [IO.Path]::GetFullPath((Join-Path $root ($Target.Replace('/', [IO.Path]::DirectorySeparatorChar))))
    $prefix = $assets.TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
    if (!$resolved.StartsWith($prefix, [StringComparison]::Ordinal)) { throw 'target escapes project assets/' }
    Assert-NoLink $resolved $root
    return $resolved
}

function Get-BlenderCandidates {
    $name = if ($IsWindows) { 'blender.exe' } else { 'blender' }
    $list = [Collections.Generic.List[string]]::new()
    if ($env:BE_BLENDER_EXE) { $list.Add($env:BE_BLENDER_EXE) }
    if ($env:BE_BLENDER_PATH) { $list.Add((Join-Path $env:BE_BLENDER_PATH $name)) }
    $cmd = Get-Command 'blender' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) { $list.Add($cmd.Source) }
    return @($list)
}

$result = $null
switch ($Action) {
    'detect' {
        $found = $null
        foreach ($candidate in (Get-BlenderCandidates)) {
            if ([IO.Path]::IsPathRooted($candidate) -and [IO.File]::Exists($candidate)) {
                $found = [IO.Path]::GetFullPath($candidate)
                break
            }
        }
        $cfg = "$env:BE_BLENDER_MCP_CONFIG"
        $url = Get-Endpoint
        $local = Get-LocalCopy
        $localOk = ($local -ne '' -and [IO.Directory]::Exists($local))
        $result = [pscustomobject]@{
            ok = $true; action = 'detect'; didInstall = $false
            blender = [pscustomobject]@{ found = ($null -ne $found -or $localOk); exe = "$found" }
            localCopy = [pscustomobject]@{
                path = $(if ($localOk) { [IO.Path]::GetFullPath($local) } else { '' })
                present = $localOk; upstreamTracked = $false; userEditable = $true
            }
            mcp = [pscustomobject]@{
                configFound = ($cfg -ne '' -and [IO.File]::Exists($cfg))
                endpointConfigured = ($url -ne '')
                endpointLocal = (Test-LocalUrl $url)
                stdioConfigured = ("$env:BE_BLENDER_MCP_CMD" -ne '')
            }
            hardwareVerified = $false; modelSuccess = $false
        }
    }
    'install' {
        $local = Get-LocalCopy
        if ($local -ne '') {
            $localFull = [IO.Path]::GetFullPath($local)
            if (![IO.Directory]::Exists($localFull)) {
                $result = Blocked "local copy directory missing: $localFull" $Action
                break
            }
            if ($InstallDir -and [IO.Path]::GetFullPath($InstallDir) -eq $localFull) {
                $result = [pscustomobject]@{
                    ok = $true; status = 'local-copy-owned'; action = $Action
                    installDir = $localFull; upstreamTracked = $false; userEditable = $true
                    reason = 'user-owned local copy; no upstream git fetch, pull or overwrite'
                    hardwareVerified = $false; modelSuccess = $false
                }
                break
            }
            $result = [pscustomobject]@{
                ok = $true; status = 'local-copy-selected'; action = $Action
                localCopy = $localFull; upstreamTracked = $false; userEditable = $true
                reason = 'local copy takes precedence; GitHub install skipped'
                hardwareVerified = $false; modelSuccess = $false
            }
            break
        }
        if (!$InstallDir -or ![IO.Path]::IsPathRooted($InstallDir)) {
            $result = Blocked 'explicit absolute -InstallDir required; no global installation' $Action
            break
        }
        $install = [IO.Path]::GetFullPath($InstallDir).TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar)
        $addon = Join-Path $install 'blender-mcp-addon.py'
        if ($Offline) {
            $ok = [IO.File]::Exists($addon) -or [IO.File]::Exists((Join-Path $install $(if ($IsWindows) { 'blender.exe' } else { 'blender' })))
            $result = [pscustomobject]@{
                ok = $ok; status = $(if ($ok) { 'verified-existing' } else { 'blocked' })
                action = $Action; installDir = $install; offline = $true
                reason = $(if ($ok) { '' } else { '[blocked] offline quick install: no verified local Blender or MCP addon under -InstallDir' })
                hardwareVerified = $false; modelSuccess = $false
            }
            break
        }
        try {
            Assert-NoLink $install $install
            if (![IO.Directory]::Exists($install)) { [void][IO.Directory]::CreateDirectory($install) }
            $mirror = Invoke-BeMirrorDownload -Url 'https://github.com/ahujasid/blender-mcp/raw/main/addon.py' -OutFile $addon -Timeout $TimeoutSeconds
            $file = Get-Item -LiteralPath $addon -Force -ErrorAction Stop
            if ($file -isnot [IO.FileInfo] -or $file.LinkType -or $file.Length -ne [long]$mirror.bytes -or $file.Length -le 0) {
                throw 'downloaded addon verification failed'
            }
            $hashOk = $true
            if ($ExpectedSha256) {
                $hashOk = ((Get-FileHash -LiteralPath $addon -Algorithm SHA256).Hash -ieq $ExpectedSha256)
                if (!$hashOk) { throw 'SHA-256 mismatch for downloaded addon' }
            }
            $result = [pscustomobject]@{
                ok = $true; status = 'installed'; action = $Action; installDir = $install
                addon = $addon; bytes = $file.Length; viaMirror = $true
                mirrorChannel = "$($mirror.mirror)"
                sha256Verified = ($ExpectedSha256 -ne '' -and $hashOk)
                hardwareVerified = $false; modelSuccess = $false
            }
        } catch {
            $result = Blocked "optional Blender install failed: $($_.Exception.Message)" $Action
        }
    }
    'start' {
        try {
            $packet = Invoke-Mcp 'initialize' @{ client = 'BlackEngine'; protocol = 'jsonrpc/2.0' }
            $result = [pscustomobject]@{
                ok = !$packet.PSObject.Properties['error']; status = $(if ($packet.PSObject.Properties['error']) { 'blocked' } else { 'started' })
                action = $Action; id = "$($packet.id)"
                reason = $(if ($packet.PSObject.Properties['error']) { '[blocked] endpoint returned error' } else { '' })
                hardwareVerified = $false; modelSuccess = $false
            }
        } catch {
            $result = Blocked "blender MCP endpoint unavailable: $($_.Exception.Message)" $Action
        }
    }
    'status' {
        try {
            $packet = Invoke-Mcp 'status' @{}
            if ($packet.PSObject.Properties['error']) {
                $result = Blocked 'endpoint returned JSON-RPC error' $Action
            } else {
                $result = [pscustomobject]@{
                    ok = $true; status = 'ready'; action = $Action; id = "$($packet.id)"
                    reason = ''; hardwareVerified = $false; modelSuccess = $false
                }
            }
        } catch {
            $reason = if ("$($_.Exception.Message)" -like '*endpoint not configured*') { 'endpoint not configured' } else { "blender MCP endpoint unavailable: $($_.Exception.Message)" }
            $result = Blocked $reason $Action
        }
    }
    'export' {
        try {
            $resolved = Test-AssetTarget $Project $Target
            $packet = Invoke-Mcp 'export' @{ project = [IO.Path]::GetFullPath($Project); target = $Target }
            if ($packet.PSObject.Properties['error']) { throw 'endpoint returned JSON-RPC error' }
            $body = ConvertTo-Json -Compress -Depth 8 -InputObject $packet.result
            if (!$body.Contains($Target)) { throw 'endpoint response did not confirm target path' }
            $file = Get-Item -LiteralPath $resolved -Force -ErrorAction SilentlyContinue
            $exists = ($file -is [IO.FileInfo]) -and !$file.LinkType -and !($file.Attributes -band [IO.FileAttributes]::ReparsePoint) -and $file.Length -gt 0
            $result = [pscustomobject]@{
                ok = $exists; status = $(if ($exists) { 'exported' } else { 'blocked' })
                action = $Action; target = $Target; resolved = $resolved
                reason = $(if ($exists) { '' } else { '[blocked] endpoint confirmed export but target file is absent or linked' })
                hardwareVerified = $false; modelSuccess = $exists
            }
        } catch {
            $detail = "$($_.Exception.Message)" -replace '^\[blocked\]\s*', ''
            $result = Blocked "export refused: $detail" $Action
        }
    }
    'check' {
        $checks = 0
        if (!(Test-RpcEnvelope ([pscustomobject]@{ jsonrpc = '2.0'; id = 'a'; result = [pscustomobject]@{} }))) { throw 'envelope check failed' }
        $checks++
        foreach ($bad in @(
            [pscustomobject]@{ jsonrpc = '1.0'; id = 'a'; result = @{} },
            [pscustomobject]@{ jsonrpc = '2.0'; id = 'a' },
            [pscustomobject]@{ jsonrpc = '2.0'; id = 'a'; result = @{}; error = [pscustomobject]@{ code = 1; message = 'x' } }
        )) { if (Test-RpcEnvelope $bad) { throw 'bad envelope accepted' }; $checks++ }
        if (Test-LocalUrl 'https://example.org/mcp') { throw 'remote endpoint accepted' }
        $checks++
        if (!(Test-LocalUrl 'http://127.0.0.1:8080/mcp')) { throw 'local endpoint refused' }
        $checks++
        $mirrorPresent = [IO.File]::Exists((Join-Path $PSScriptRoot 'github-mirror.ps1'))
        $result = [pscustomobject]@{
            ok = $true; action = $Action; checks = $checks
            mirrorHelperPresent = $mirrorPresent
            installMode = 'optional-explicit-only'
            localCopyOverride = $true; upstreamTracked = $false; userEditable = $true
            hardwareVerified = $false; modelSuccess = $false
        }
    }
}
Emit $result
