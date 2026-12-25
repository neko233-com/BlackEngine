#requires -Version 7.5
# BlackEngine self-update transport helper (TLS, ZIP extraction, process preflight).
# All version/route/hash decisions live in src/tools/SelfUpdate.wang; this helper
# performs only explicit OS/HTTPS operations with fixed arguments.
param(
    [Parameter(Mandatory = $true)][ValidateSet('check','download','preflight','extract','backup','apply','restore')][string]$Mode,
    [string]$ApiUrl = '',
    [string]$Url = '',
    [string]$Out = '',
    [string]$Sha256 = '',
    [string]$InstallRoot = '',
    [string]$BackupDir = '',
    [string]$PayloadDir = '',
    [string]$Repo = 'neko233-com/BlackEngine'
)
$ErrorActionPreference = 'Stop'
function Emit([object]$obj) { $obj | ConvertTo-Json -Compress -Depth 4 }

function Assert-SafePath([string]$Path) {
    if (!$Path -or $Path.Contains('..') -or $Path.Contains("`0")) { throw 'Unsafe path' }
    $full = [IO.Path]::GetFullPath($Path)
    return $full
}

switch ($Mode) {
    'check' {
        if (!$ApiUrl -or !($ApiUrl -cmatch '^https://' -or $ApiUrl -cmatch '^http://127\.0\.0\.1:')) {
            throw 'Expected https:// API URL or loopback test API URL'
        }
        $headers = @{ 'User-Agent' = 'BlackEngine-Update/1'; 'Accept' = 'application/vnd.github+json' }
        if ($env:BE_GITHUB_TOKEN) { $headers['Authorization'] = 'Bearer ' + $env:BE_GITHUB_TOKEN }
        $resp = Invoke-RestMethod -Uri $ApiUrl -Headers $headers -TimeoutSec 20
        $tag = [string]$resp.tag_name
        if ($tag -match '^v?(\d+\.\d+\.\d+(?:-[a-z0-9.-]+)?)$') { $tag = $Matches[1] }
        else { throw 'Invalid release tag from GitHub' }
        Emit ([ordered]@{ ok = $true; tag = $tag; raw = ($resp | ConvertTo-Json -Compress -Depth 8) })
    }
    'download' {
        if (!$Url -or !($Url -cmatch '^https://' -or $Url -cmatch '^http://127\.0\.0\.1:')) {
            throw 'Expected https:// asset URL or loopback test URL'
        }
        if (!$Out -or !$Sha256 -or $Sha256 -cnotmatch '\A[0-9a-f]{64}\z') { throw 'Expected -Out and 64-hex -Sha256' }
        $dest = Assert-SafePath $Out
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))
        $tmp = $dest + '.part'
        try {
            Invoke-WebRequest -Uri $Url -OutFile $tmp -TimeoutSec 300 -UseBasicParsing
            $actual = (Get-FileHash -LiteralPath $tmp -Algorithm SHA256).Hash.ToLowerInvariant()
            if ($actual -cne $Sha256) { throw "SHA-256 mismatch: expected $Sha256, got $actual" }
            [IO.File]::Move($tmp, $dest, $true)
        } finally {
            if ([IO.File]::Exists($tmp)) { [IO.File]::Delete($tmp) }
        }
        Emit ([ordered]@{ ok = $true; path = $dest; sha256 = $actual })
    }
    'preflight' {
        $names = @('BlackEngine-Editor', 'blackengine', 'blackengine-studio', 'be-build')
        $install = if ($InstallRoot) { Assert-SafePath $InstallRoot } else { '' }
        $running = @(Get-Process -Name $names -ErrorAction SilentlyContinue | Where-Object {
            if (!$install) { return $true }
            try {
                if (!$_.Path -or !$_.Path.StartsWith($install, [StringComparison]::OrdinalIgnoreCase)) { return $false }
                return !$_.Path.Contains('/build/be-tools/') -and !$_.Path.Contains('\build\be-tools\')
            }
            catch { return $false }
        } | ForEach-Object { "$($_.ProcessName):$($_.Id)" })
        Emit ([ordered]@{ ok = ($running.Count -eq 0); running = ($running -join ',') })
    }
    'extract' {
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $zipPath = Assert-SafePath $Url
        $dest = Assert-SafePath $PayloadDir
        if ([IO.File]::Exists($dest) -or [IO.Directory]::Exists($dest)) { throw 'Staging payload already exists' }
        [void][IO.Directory]::CreateDirectory($dest)
        $archive = [IO.Compression.ZipFile]::OpenRead($zipPath)
        try {
            foreach ($entry in $archive.Entries) {
                $name = $entry.FullName.Replace('\', '/')
                if ($name.StartsWith('/') -or $name.Contains('..') -or $name.Contains(':')) { throw "Unsafe ZIP entry: $name" }
                $target = [IO.Path]::GetFullPath([IO.Path]::Combine($dest, $name))
                if (!$target.StartsWith($dest, [StringComparison]::Ordinal)) { throw "ZIP escapes staging: $name" }
                if ($name.EndsWith('/')) { [void][IO.Directory]::CreateDirectory($target) }
                else {
                    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($target))
                    $stream = $entry.Open()
                    try {
                        $fs = [IO.File]::Create($target)
                        try { $stream.CopyTo($fs) } finally { $fs.Dispose() }
                    } finally { $stream.Dispose() }
                }
            }
        } finally { $archive.Dispose() }
        Emit ([ordered]@{ ok = $true; payload = $dest })
    }
    { $_ -in 'backup','apply','restore' } {
        $install = Assert-SafePath $InstallRoot
        $source = Assert-SafePath $(if ($Mode -eq 'apply') { $PayloadDir } else { $BackupDir })
        $targetRoot = Assert-SafePath $(if ($Mode -eq 'backup') { $BackupDir } else { $InstallRoot })
        if (![IO.Directory]::Exists($install) -or (![IO.Directory]::Exists($source) -and $Mode -cne 'backup')) {
            throw 'Install root or source directory missing'
        }
        $srcRoot = if ($Mode -eq 'backup') { $install } else { $source }
        $dstRoot = if ($Mode -eq 'backup') { $targetRoot } else { $install }
        [void][IO.Directory]::CreateDirectory($dstRoot)
        $count = 0
        $files = @(Get-ChildItem -LiteralPath $srcRoot -Recurse -File -Force)
        foreach ($file in $files) {
            $rel = [IO.Path]::GetRelativePath($srcRoot, $file.FullName)
            if ($rel.Split([char[]]@('/', '\')) -contains '.be') { continue }
            if ($Mode -eq 'backup' -and $rel -eq '.be-update.json') { continue }
            $to = [IO.Path]::GetFullPath([IO.Path]::Combine($dstRoot, $rel))
            if (!$to.StartsWith($dstRoot, [StringComparison]::Ordinal)) { throw "Unsafe relative path: $rel" }
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($to))
            [IO.File]::Copy($file.FullName, $to, $true)
            $count++
        }
        Emit ([ordered]@{ ok = $true; files = $count })
    }
}
