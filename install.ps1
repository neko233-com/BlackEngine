<#
.SYNOPSIS
Install the verified BlackEngine Full MSI for the current Windows x64 user.
.EXAMPLE
.\install.ps1 -Version 0.4.13 -VerifyOnly
.EXAMPLE
.\install.ps1 -Package 'D:\Builds\blackengine-0.4.14-preview.1-windows-x64-Full.msi'
.DESCRIPTION
Without -Package, download the latest stable release or the specified stable
version over HTTPS. For offline use, supply the MSI and its trusted
SHA256SUMS.txt in the same directory or select the manifest with -Checksums.
Use -VerifyOnly to check the archive without invoking Windows Installer.
#>
#requires -Version 5.1
[CmdletBinding(PositionalBinding=$false)]
param(
    [ValidateNotNullOrEmpty()][string]$Version = 'latest',
    [ValidateNotNullOrEmpty()][string]$Package,
    [ValidateNotNullOrEmpty()][string]$Checksums,
    [ValidateNotNullOrEmpty()][string]$LogPath,
    [switch]$VerifyOnly
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Get-BlackEngineInput([string]$Path) {
    $item = Get-Item -LiteralPath $Path -Force
    if ($item -isnot [IO.FileInfo] -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or !$item.Length) {
        throw "Expected a non-empty regular file: $Path"
    }
    return $item
}

function Save-BlackEngineAsset([string]$Url, [string]$Output, [int64]$Limit) {
    # Windows PowerShell 5.1 has no switch to reject HTTPS downgrades.
    # Follow GitHub's asset redirects explicitly without sending credentials.
    Add-Type -AssemblyName System.Net.Http
    $handler = [Net.Http.HttpClientHandler]::new()
    $handler.AllowAutoRedirect = $false
    $client = [Net.Http.HttpClient]::new($handler)
    $client.Timeout = [TimeSpan]::FromMinutes(10)
    $uri = [uri]$Url
    try {
        for ($hop=0; $hop -lt 8; $hop++) {
            if ($uri.Scheme -ne 'https' -or !$uri.IsDefaultPort -or $uri.UserInfo -or
                $uri.Host -notin 'github.com','objects.githubusercontent.com','release-assets.githubusercontent.com','github-releases.githubusercontent.com') {
                throw 'Untrusted BlackEngine asset redirect.'
            }
            $response = $client.GetAsync($uri,[Net.Http.HttpCompletionOption]::ResponseHeadersRead).GetAwaiter().GetResult()
            try {
                if ([int]$response.StatusCode -in 301,302,303,307,308 -and $response.Headers.Location) {
                    $uri = [uri]::new($uri,$response.Headers.Location)
                    continue
                }
                if ([int]$response.StatusCode -ne 200) {
                    throw "BlackEngine download failed (HTTP $([int]$response.StatusCode)): $Url"
                }
                $stream = $response.Content.ReadAsStreamAsync().GetAwaiter().GetResult()
                if ($stream.CanTimeout) { $stream.ReadTimeout = 60000 }
                $file = [IO.File]::Open($Output,'CreateNew','Write','None')
                try {
                    $buffer = [byte[]]::new(65536)
                    while (($length=$stream.Read($buffer,0,$buffer.Length)) -gt 0) {
                        if ($file.Length + $length -gt $Limit) { throw 'BlackEngine release manifest is too large.' }
                        $file.Write($buffer,0,$length)
                    }
                } finally { $file.Dispose() }
                return
            } finally { $response.Dispose() }
        }
        throw 'Too many BlackEngine asset redirects.'
    } finally { $client.Dispose() }
}

$component = '(?:0|[1-9][0-9]{0,2})'
$semver = "$component\.$component\.$component"
if ($Package) { $semver += "(?:-preview\.$component)?" }
if ($Version -cne 'latest') {
    if ($Version -cnotmatch "\Av?$semver\z") { throw 'Use a stable version X.Y.Z or specify a local preview MSI.' }
    $Version = $Version.TrimStart('v')
}
if ($Checksums -and !$Package) { throw '-Checksums requires a local -Package.' }
if ($VerifyOnly -and $LogPath) { throw '-VerifyOnly does not write an installation log.' }
if (!$VerifyOnly -and ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT -or
    [Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString() -ne 'X64')) {
    throw 'Installing the MSI requires Windows x64. Use -VerifyOnly to check its digest on another host.'
}

$release = 'https://github.com/neko233-com/BlackEngine/releases'
$pattern = "\Ablackengine-($semver)-windows-x64-Full\.msi\z"
$scratch = $null
try {
    if (!$Package -or !$VerifyOnly) {
        $candidate = Join-Path ([IO.Path]::GetTempPath()) ('blackengine-install-' + [guid]::NewGuid().ToString('N'))
        $scratch = (New-Item -ItemType Directory -Path $candidate).FullName
    }
    if ($Package) {
        $source = Get-BlackEngineInput $Package
        if ($source.Name -cnotmatch $pattern) { throw 'Use the original BlackEngine Windows x64 Full MSI filename.' }
        $selected = $Matches[1]
        if ($Version -cne 'latest' -and $selected -cne $Version) { throw 'The local MSI does not match -Version.' }
        $Version = $selected
        if (!$Checksums) { $Checksums = Join-Path $source.DirectoryName 'SHA256SUMS.txt' }
    } else {
        $prefix = if ($Version -ceq 'latest') { "$release/latest/download" } else { "$release/download/v$Version" }
        $Checksums = Join-Path $scratch 'SHA256SUMS.txt'
        Save-BlackEngineAsset "$prefix/SHA256SUMS.txt" $Checksums 1MB
    }
    $manifest = Get-BlackEngineInput $Checksums
    if ($manifest.Length -gt 1MB) { throw 'BlackEngine release manifest is too large.' }
    $expected = $null
    foreach ($line in [IO.File]::ReadAllLines($manifest.FullName,[Text.UTF8Encoding]::new($false,$true))) {
        if (!$line) { continue }
        if ($line -cnotmatch '\A([a-fA-F0-9]{64}) [ *]([a-zA-Z0-9][a-zA-Z0-9_.-]*)\z') {
            throw 'Invalid SHA256SUMS.txt entry.'
        }
        $digest = $Matches[1]
        $leaf = $Matches[2]
        if ($leaf -cnotmatch $pattern) { continue }
        if ($Version -cne 'latest' -and $Matches[1] -cne $Version) { continue }
        if ($expected) { throw 'Ambiguous or duplicate MSI in SHA256SUMS.txt.' }
        $expected = $digest
        $name = $leaf
        $selected = $Matches[1]
    }
    if (!$expected) { throw 'No matching Windows x64 Full MSI in SHA256SUMS.txt.' }
    if (!$Package) {
        $msi = Join-Path $scratch $name
        Save-BlackEngineAsset "$release/download/v$selected/$name" $msi ([int64]::MaxValue)
    } elseif ($VerifyOnly) {
        $msi = $source.FullName
    } else {
        $msi = Join-Path $scratch $name
        [IO.File]::Copy($source.FullName,$msi)
    }
    # Hold a read-only share from the first byte hashed through msiexec.
    $inputFile = [IO.File]::Open($msi,'Open','Read','Read')
    try {
        $hash = (Get-FileHash -InputStream $inputFile -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($hash -ine $expected) { throw "SHA-256 mismatch: $name" }
        $code = $null
        if (!$VerifyOnly) {
            if (!$LogPath) { $LogPath = Join-Path ([IO.Path]::GetTempPath()) ('blackengine-' + [guid]::NewGuid().ToString('N') + '.log') }
            $LogPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($LogPath)
            if ($LogPath -match '["\r\n]' -or $LogPath -notmatch '\.log\z' -or (Test-Path -LiteralPath $LogPath) -or
                ![IO.Directory]::Exists([IO.Path]::GetDirectoryName($LogPath))) {
                throw 'Choose an unused .log path in an existing directory.'
            }
            $exe = Join-Path ([Environment]::SystemDirectory) 'msiexec.exe'
            $arguments = @('/i',('"'+$msi+'"'),'/qn','/norestart','/l*v',('"'+$LogPath+'"'))
            $process = Start-Process -FilePath $exe -ArgumentList $arguments -WorkingDirectory $scratch -PassThru -Wait
            $code = $process.ExitCode
            if ($code -notin 0,3010) { throw "MSI installation failed ($code). See $LogPath" }
        }
        [pscustomobject]@{
            Version=$selected; Package=$name; Sha256=$hash; Verified=$true; Installed=!$VerifyOnly
            ExitCode=$code; RebootRequired=($code -eq 3010); LogPath=$LogPath
        }
    } finally { $inputFile.Dispose() }
} finally {
    if ($scratch -and [IO.Directory]::Exists($scratch)) { [IO.Directory]::Delete($scratch,$true) }
}
