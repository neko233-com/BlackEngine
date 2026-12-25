#requires -Version 7.7
# Local-only MCP client adapters for Tripo and Suno authoring tools.
# No API keys or credentials are stored in the repository.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('tripo','suno')][string]$Adapter,
    [ValidateSet('capabilities','status','request','validate','install')][string]$Action = 'capabilities',
    [string]$Method = '',
    [string]$RequestFile = '',
    [string]$ResponseFile = '',
    [string]$InstallDir = '',
    [string]$LocalCopy = '',
    [string]$ExpectedSha256 = '',
    [switch]$AllowInstall,
    [switch]$Offline,
    [ValidateRange(1, 120)][int]$TimeoutSeconds = 20
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$script:Manifest = @{
    tripo = [ordered]@{
        format = 'blackengine.mcp-tripo/1'; group = 'AI'
        env = 'BE_MCP_TRIPO_URL'; staging = '.be-authoring/tripo/'
        runtimeTarget = 'assets/models/'; ext = '.glb'
        methods = @('initialize','capabilities','generate_model','status')
        repoFile = 'https://github.com/neko233-com/BlackEngine/raw/main/packages/BlackEngine-MCP-Tripo/README.md'
    }
    suno = [ordered]@{
        format = 'blackengine.mcp-suno/1'; group = 'AI'
        env = 'BE_MCP_SUNO_URL'; staging = '.be-authoring/suno/'
        runtimeTarget = ''; ext = '.wav'
        methods = @('initialize','capabilities','generate_audio','status')
        repoFile = 'https://github.com/neko233-com/BlackEngine/raw/main/packages/BlackEngine-MCP-Suno/README.md'
    }
}

function Emit([object]$Value) {
    Write-Output (ConvertTo-Json -Compress -Depth 8 -InputObject $Value)
}

function Blocked([string]$Reason, [string]$ActionName) {
    return [pscustomobject]@{
        ok = $false; status = 'blocked'; adapter = $Adapter; action = $ActionName
        reason = '[blocked] ' + $Reason; runtimeAdded = $false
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

function Test-NoCredentials([string]$Text) {
    if ($Text -match '(?i)"(api[_-]?key|access[_-]?token|secret|password|authorization|bearer)"\s*:') { return $false }
    return $true
}

function Get-BoundedJson([string]$File) {
    if (!$File -or ![IO.Path]::IsPathRooted($File) -or ![IO.File]::Exists($File)) {
        throw 'expected an absolute existing JSON file'
    }
    Assert-NoLink $File ([IO.Path]::GetTempPath())
    $info = Get-Item -LiteralPath $File -Force
    if ($info -isnot [IO.FileInfo] -or $info.Length -le 0 -or $info.Length -gt 65536) { throw 'JSON file size out of bounds' }
    $text = [IO.File]::ReadAllText($File)
    if (-not (Test-NoCredentials $text)) { throw 'credential fields refused in request/response' }
    return ($text | ConvertFrom-Json)
}

function Test-StagedOutput([string]$AdapterName, [object]$Result) {
    $cfg = $script:Manifest[$AdapterName]
    $head = $cfg.staging
    $ext = $cfg.ext
    if ($null -eq $Result) { return $false }
    $json = ConvertTo-Json -Compress -Depth 8 -InputObject $Result
    if ($json -match '(?i)"(autoAdd|autoAddToRuntime|runtimeAdded|addedToRuntime)"\s*:\s*true') { return $false }
    if ($json.Contains('assets/')) { return $false }
    if ($Result -is [pscustomobject]) {
        foreach ($prop in $Result.PSObject.Properties) {
            if ($prop.Name -notin @('staged','workspace','path','output','file')) { continue }
            $value = "$($prop.Value)"
            if (!$value.StartsWith($head, [StringComparison]::Ordinal) -or !$value.EndsWith($ext, [StringComparison]::OrdinalIgnoreCase)) { return $false }
            $name = $value.Substring($head.Length, $value.Length - $head.Length - $ext.Length)
            if ($name -eq '' -or $name.Contains('/') -or $name.Contains('\') -or $name.Contains('..') -or $name.Contains(':')) { return $false }
        }
    }
    return $json.Contains($head)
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

function Invoke-LocalHttp([string]$Url, [string]$Method, [object]$Params, [int]$Timeout) {
    if (!(Test-LocalUrl $Url)) { throw '[blocked] non-local endpoint refused' }
    $body = ConvertTo-Json -Compress -Depth 8 -InputObject ([ordered]@{
        jsonrpc = '2.0'; id = 'be-' + $Adapter + '-1'; method = $Method; params = $Params
    })
    if (-not (Test-NoCredentials $body)) { throw 'credential fields refused in request' }
    $response = Invoke-WebRequest -Uri $Url -Method Post -ContentType 'application/json' -Body $body -TimeoutSec $Timeout -UseBasicParsing
    $packet = $response.Content | ConvertFrom-Json
    if (!(Test-RpcEnvelope $packet)) { throw 'endpoint returned invalid JSON-RPC envelope' }
    return $packet
}

$cfg = $script:Manifest[$Adapter]
$endpoint = [string][Environment]::GetEnvironmentVariable($cfg.env)
$localCopy = if ($LocalCopy) { $LocalCopy.Trim() } else { "$env:BE_AI_LOCAL_COPY".Trim() }
$result = $null
switch ($Action) {
    'capabilities' {
        $result = [pscustomobject]@{
            ok = $true; action = $Action; adapter = $Adapter
            format = $cfg.format; group = $cfg.group; protocol = 'jsonrpc/2.0'
            transport = @('local-http'); methods = $cfg.methods
            staging = $cfg.staging; runtimeTarget = $cfg.runtimeTarget
            autoAddToRuntime = $false; credentialsInRepo = $false
            endpointConfigured = ($endpoint -ne '')
            endpointLocal = (Test-LocalUrl $endpoint)
            endpointStatus = $(if (Test-LocalUrl $endpoint) { 'configured-local' } else { '[blocked] endpoint not configured' })
            localCopy = [pscustomobject]@{
                path = $(if ($localCopy -and [IO.Directory]::Exists($localCopy)) { [IO.Path]::GetFullPath($localCopy) } else { '' })
                upstreamTracked = $false; userEditable = $true
            }
            runtimeAdded = $false
        }
    }
    'status' {
        if (!(Test-LocalUrl $endpoint)) {
            $result = Blocked 'endpoint not configured' $Action
            break
        }
        try {
            $packet = Invoke-LocalHttp $endpoint 'status' @{} $TimeoutSeconds
            if ($packet.PSObject.Properties['error']) {
                $result = Blocked 'endpoint returned JSON-RPC error' $Action
            } else {
                $result = [pscustomobject]@{
                    ok = $true; status = 'ready'; adapter = $Adapter; action = $Action
                    id = "$($packet.id)"; endpointLocal = $true; runtimeAdded = $false
                }
            }
        } catch {
            $result = Blocked "endpoint unavailable: $($_.Exception.Message)" $Action
        }
    }
    'request' {
        if (!(Test-LocalUrl $endpoint)) {
            $result = Blocked 'endpoint not configured' $Action
            break
        }
        if (!$Method -or $Method -notin $cfg.methods) {
            $result = Blocked "method not in adapter capability manifest: $Method" $Action
            break
        }
        try {
            $params = if ($RequestFile) { Get-BoundedJson $RequestFile } else { [pscustomobject]@{} }
            $packet = Invoke-LocalHttp $endpoint $Method $params $TimeoutSeconds
            if ($packet.PSObject.Properties['error']) {
                $result = [pscustomobject]@{
                    ok = $false; status = 'blocked'; adapter = $Adapter; action = $Action
                    reason = '[blocked] endpoint returned JSON-RPC error'; runtimeAdded = $false
                }
                break
            }
            $staged = Test-StagedOutput $Adapter $packet.result
            $result = [pscustomobject]@{
                ok = $staged; status = $(if ($staged) { 'staged' } else { 'blocked' })
                adapter = $Adapter; action = $Action; method = $Method
                id = "$($packet.id)"
                reason = $(if ($staged) { '' } else { '[blocked] generated output not confined to editor-only authoring workspace' })
                runtimeAdded = $false
            }
        } catch {
            $result = Blocked "request refused: $($_.Exception.Message)" $Action
        }
    }
    'validate' {
        try {
            $req = Get-BoundedJson $RequestFile
            $res = Get-BoundedJson $ResponseFile
            if (!(Test-RpcEnvelope $req) -or $null -eq $req.PSObject.Properties['method']) { throw 'invalid request envelope' }
            if (!(Test-RpcEnvelope $res) -or (-not $res.PSObject.Properties['result'] -and -not $res.PSObject.Properties['error'])) { throw 'invalid response envelope' }
            if ("$($req.id)" -cne "$($res.id)") { throw 'request/response id mismatch' }
            if ($req.method -notin $cfg.methods) { throw 'method not in capability manifest' }
            $staged = $true
            if (!$res.PSObject.Properties['error']) { $staged = Test-StagedOutput $Adapter $res.result }
            $result = [pscustomobject]@{
                ok = $staged; status = $(if ($staged) { 'validated' } else { 'blocked' })
                adapter = $Adapter; action = $Action; method = $req.method
                id = "$($res.id)"
                reason = $(if ($staged) { '' } else { '[blocked] output not staged in editor-only authoring workspace' })
                runtimeAdded = $false
            }
        } catch {
            $result = Blocked "validate refused: $($_.Exception.Message)" $Action
        }
    }
    'install' {
        if ($localCopy -ne '') {
            $localFull = [IO.Path]::GetFullPath($localCopy)
            if (![IO.Directory]::Exists($localFull)) {
                $result = Blocked "local copy directory missing: $localFull" $Action
                break
            }
            $result = [pscustomobject]@{
                ok = $true; status = 'local-copy-owned'; adapter = $Adapter; action = $Action
                localCopy = $localFull; upstreamTracked = $false; userEditable = $true
                reason = 'user-owned local copy; no upstream git fetch, pull or overwrite'
                runtimeAdded = $false
            }
            break
        }
        if (!$AllowInstall) {
            $result = Blocked 'install requires -AllowInstall' $Action
            break
        }
        if (!$InstallDir -or ![IO.Path]::IsPathRooted($InstallDir)) {
            $result = Blocked 'explicit absolute -InstallDir required; no global installation' $Action
            break
        }
        $install = [IO.Path]::GetFullPath($InstallDir).TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar)
        $file = Join-Path $install ($Adapter + '-adapter-manifest.txt')
        if ($Offline) {
            $ok = [IO.File]::Exists($file)
            $result = [pscustomobject]@{
                ok = $ok; status = $(if ($ok) { 'verified-existing' } else { 'blocked' })
                adapter = $Adapter; action = $Action; offline = $true
                reason = $(if ($ok) { '' } else { '[blocked] offline adapter install: no verified local manifest' })
                runtimeAdded = $false
            }
            break
        }
        try {
            Assert-NoLink $install $install
            if (![IO.Directory]::Exists($install)) { [void][IO.Directory]::CreateDirectory($install) }
            $mirror = Invoke-BeMirrorDownload -Url $cfg.repoFile -OutFile $file -Timeout $TimeoutSeconds
            $info = Get-Item -LiteralPath $file -Force -ErrorAction Stop
            if ($info -isnot [IO.FileInfo] -or $info.LinkType -or $info.Length -ne [long]$mirror.bytes -or $info.Length -le 0) {
                throw 'downloaded adapter manifest verification failed'
            }
            $hashOk = $true
            if ($ExpectedSha256) {
                $hashOk = ((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -ieq $ExpectedSha256)
                if (!$hashOk) { throw 'SHA-256 mismatch for downloaded adapter manifest' }
            }
            $result = [pscustomobject]@{
                ok = $true; status = 'installed'; adapter = $Adapter; action = $Action
                installDir = $install; file = $file; bytes = $info.Length
                viaMirror = $true; mirrorChannel = "$($mirror.mirror)"
                sha256Verified = ($ExpectedSha256 -ne '' -and $hashOk)
                runtimeAdded = $false
            }
        } catch {
            $result = Blocked "optional adapter install failed: $($_.Exception.Message)" $Action
        }
    }
}
Emit $result
