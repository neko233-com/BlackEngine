#requires -Version 7.7
function Assert-Physical([string]$Path,[bool]$Directory) {
    $item=Get-Item -LiteralPath $Path -Force
    if ($item.PSIsContainer -ne $Directory -or $item.LinkType -or
        ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {throw "Expected unlinked path: $Path"}
    if (!$Directory) {$item=$item.Directory}
    while ($item) {
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {throw 'Linked parent directory'}
        $item=$item.Parent
    }
}

function Read-Data([string]$Path,[int]$Max) {
    Assert-Physical $Path $false
    if ([IO.FileInfo]::new($Path).Length -gt $Max) {throw 'Oversized CDN metadata'}
    return [IO.File]::ReadAllText($Path)
}

function Get-TextHash([string]$Text) {
    [Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($Text)))
}
function Assert-OutsideProject([string]$Path) {
    if (![IO.Path]::IsPathFullyQualified($Path) -or
        [IO.Path]::GetFullPath($Path).StartsWith($root+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)) {
        throw 'Expected an absolute path outside the project'
    }
}
function Invoke-BeBuildStep([string]$Phase,[string]$Request,$Handler,[string]$Name) {
    if ((Get-FileHash -LiteralPath $Handler.path).Hash -cne $Handler.hash) {throw 'Adapter changed, preview again'}
    $shell=Join-Path $PSHOME $(if ($IsWindows) {'pwsh.exe'} else {'pwsh'})
    $info=[Diagnostics.ProcessStartInfo]::new($shell)
    $info.WorkingDirectory=$PSScriptRoot
    foreach ($arg in '-NoProfile','-NonInteractive','-File',$Handler.path,'-Request',$Request) {$info.ArgumentList.Add($arg)}
    $info.UseShellExecute=$false
    $info.CreateNoWindow=$true
    $info.RedirectStandardOutput=$info.RedirectStandardError=$true
    $proc=[Diagnostics.Process]::Start($info)
    try {
        $stdout=$proc.StandardOutput.BaseStream.CopyToAsync([IO.Stream]::Null)
        $stderr=$proc.StandardError.BaseStream.CopyToAsync([IO.Stream]::Null)
        if (!$proc.WaitForExit(900000)) {$proc.Kill($true);throw "Build step timed out: $Phase"}
        if ($proc.ExitCode) {throw "Step failed: $($Name) / $Phase (exit $($proc.ExitCode))"}
    } finally {$proc.Dispose()}
}
function Publish-BeLocalCdn {
    $dest="$root/.local-cdn-server"
    if (![IO.Directory]::Exists($dest)) {[void][IO.Directory]::CreateDirectory($dest)}
    Assert-Physical $dest $true
    foreach ($file in $objects) {
        $target=Join-Path $dest $file.path
        $parent=[IO.Path]::GetDirectoryName($target)
        [void][IO.Directory]::CreateDirectory($parent)
        Assert-Physical $parent $true
        $tmp=Join-Path $parent ('.'+[IO.Path]::GetRandomFileName())
        try {
            [IO.File]::Copy((Join-Path $source $file.path),$tmp)
            if ((Get-FileHash -LiteralPath $tmp).Hash -ne $file.sha256) {throw 'Build changed while staging'}
            [IO.File]::Move($tmp,$target,$true)
        } finally {[IO.File]::Delete($tmp)}
    }
}
