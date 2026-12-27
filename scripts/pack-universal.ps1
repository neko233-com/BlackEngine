#requires -Version 7.7
# Target-parameterized BlackEngine release pack: windows-x64, macos-arm64, linux-x64|arm64.
# Reuses the verified Full desktop payload and per-entry SHA-256 archive readback.
[CmdletBinding()]
param(
    [ValidateSet('windows-x64','macos-arm64','linux-x64','linux-arm64')][string]$Target = 'windows-x64',
    [string]$Version = '',
    [switch]$Msi,
    [bool]$WithModel = $true,
    [bool]$WithDownloader = $true,
    [switch]$Plan
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (!$Version) {
    $toml = Get-Content -LiteralPath (Join-Path $root 'wang.toml') -Raw
    $Version = [regex]::Match($toml, '(?m)^version\s*=\s*"([^"]+)"').Groups[1].Value
}
if (!$Version) { throw 'version not found in wang.toml' }
. "$PSScriptRoot/desktop-distribution.ps1"
$desktopPlan = Get-BeDesktopPlan -Target $Target -Profile Full -WithModel:$WithModel -WithDownloader:$WithDownloader
if ($Plan) {
    [ordered]@{
        ok = $true; format = 'be.pack/1'; product = 'blackengine'; version = $Version
        target = $Target; profile = 'Full'; install = $false
        artifact = "blackengine-$Version-$Target.zip"
        checksum = 'SHA256SUMS.txt'; launcher = $desktopPlan.launcher
        files = $desktopPlan.files; release = $Version
        withModel = $WithModel; withDownloader = $WithDownloader
        packaged = ($Target -ne 'linux-x64' -and $Target -ne 'linux-arm64')
    } | ConvertTo-Json -Depth 5 -Compress
    return
}
if ($Target -ceq 'windows-x64') {
    $args = @('-Version', $Version)
    if ($Msi) { $args += '-Msi' }
    if (!$WithModel) { $args += '-WithModel:false' }
    if (!$WithDownloader) { $args += '-WithDownloader:false' }
    & "$PSScriptRoot/pack.ps1" @args
    return
}
if ($Target -ceq 'linux-x64' -or $Target -ceq 'linux-arm64') {
    throw 'Linux release packaging and validation are deferred; use -Plan for route inspection only.'
}
$arch = [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture
if ($IsMacOS) {
    if ($Target -cne 'macos-arm64' -or $arch -ne [Runtime.InteropServices.Architecture]::Arm64) {
        throw 'macos-arm64 release tooling requires a macOS arm64 host.'
    }
} else {
    throw "Real $Target release tooling requires a macOS arm64 host."
}
. "$root/editor/tools/resolve-compiler.ps1"
$wang = Resolve-EditorCompiler
$dist = Join-Path $root 'dist'
$pkgName = "blackengine-$Version-$Target"
$run = New-BeRunCache
Push-Location $root
try {
    if ((Get-Item -LiteralPath $dist -ErrorAction SilentlyContinue).LinkType) { throw 'Unsafe dist directory' }
    if ((Get-Item -LiteralPath (Join-Path $root 'build') -ErrorAction SilentlyContinue).LinkType) { throw 'Unsafe build directory' }
    [void][IO.Directory]::CreateDirectory($dist)
    $stage = Join-Path $run.FullName $pkgName
    $result = & "$root/tools/desktop-distribution.ps1" -Action Stage -Profile Full -Target $Target `
        -Out $stage -WangExe $wang -WithModel:$WithModel -WithDownloader:$WithDownloader | ConvertFrom-Json
    if (!$result.ok -or $result.files -ne $desktopPlan.files.Count -or $result.launcher -cne $desktopPlan.launcher) {
        throw 'Staged desktop and target plans differ'
    }
    Assert-BeDesktopTree $desktopPlan $stage
    $leaf = "$pkgName.zip"
    $archive = Join-Path $run.FullName $leaf
    [IO.Compression.ZipFile]::CreateFromDirectory($stage, $archive, [IO.Compression.CompressionLevel]::Optimal, $true)
    $zip = [IO.Compression.ZipFile]::OpenRead($archive)
    try {
        if ($zip.Entries.Count -ne $desktopPlan.files.Count) { throw 'Unexpected portable file count' }
        foreach ($rel in $desktopPlan.files) {
            $entry = $zip.GetEntry("$pkgName/$rel")
            if (!$entry) { throw "Missing portable file: $rel" }
            $stream = $entry.Open()
            try { $hash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($stream)) }
            finally { $stream.Dispose() }
            if ($hash -cne (Get-FileHash -LiteralPath "$stage/$rel" -Algorithm SHA256).Hash) {
                throw "Portable payload mismatch: $rel"
            }
        }
    } finally { $zip.Dispose() }
    $sha = (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash
    $sum = Join-Path $run.FullName 'SHA256SUMS.txt'
    "$sha  $leaf" | Set-Content -LiteralPath $sum -Encoding ascii
    [IO.File]::Move($archive, (Join-Path $dist $leaf), $true)
    [IO.File]::Move($sum, (Join-Path $dist 'SHA256SUMS.txt'), $true)
    [IO.File]::Copy((Join-Path $dist 'SHA256SUMS.txt'), (Join-Path $dist "SHA256SUMS-$Target.txt"), $true)
    "  path   $(Join-Path $dist $leaf)"
    "  sha    $sha"
} finally {
    Pop-Location
    Close-BeRunCache $run
}
