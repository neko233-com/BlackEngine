#requires -Version 7.7
# The portable ZIP and optional MSI share the verified Full desktop payload.
[CmdletBinding()]
param(
    [string]$Version = "",
    [switch]$Msi,
    [switch]$WithDownloader,
    [switch]$WithModel,
    [switch]$Plan
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
if (-not $Version) {
    $toml = Get-Content -LiteralPath (Join-Path $root "wang.toml") -Raw
    $m = [regex]::Match($toml, 'version\s*=\s*"([^"]+)"')
    if (-not $m.Success) { throw "version not found in wang.toml" }
    $Version = $m.Groups[1].Value
}

. "$PSScriptRoot/windows-release.ps1"
$overrides=Get-BeWindowsAppOverrides $PSBoundParameters
$release=Get-BeWindowsReleasePlan -Version $Version -Msi:$Msi @overrides
if ($Plan) { $release | ConvertTo-Json -Depth 5 -Compress; return }
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') {
    throw 'Windows x64 release tooling requires a Windows x64 host.'
}
. "$root/tools/wang.ps1"
. "$root/tools/resolve-gui.ps1"
$selection=Get-BeWindowsPayload $release $root
$apps=@{WithDownloader=$release.withDownloader;WithModel=$release.withModel}
if ($Version -cne $release.release) { throw "Version mismatch: expected $Version, got $($release.release)" }
$payload=$selection.files
if ($Msi) {
    $candidate = Find-BeWixCompiler $root
    if (!$candidate) { throw 'BlackEngine Tools MSI requires WiX 5 or 7.' }
    $wixVersion = "$(Invoke-BeProcess $candidate @('--version') 30)"
    if ($wixVersion -notmatch '^(5|7)\.') { throw "BlackEngine Tools MSI requires WiX 5 or 7, found $wixVersion." }
    $wix = $candidate
}
$wang = Get-Wang

$dist = Join-Path $root "dist"
$pkgName = $release.name
$run = New-BeRunCache
Push-Location $root
try {
    "pack: $($release.artifact)"
    # Each invocation packages only freshly produced files, never an older stage.
    if ((Get-Item -LiteralPath $dist -ErrorAction SilentlyContinue).LinkType) { throw "Unsafe dist directory" }
    $stage = Join-Path $run.FullName $pkgName
    New-Item -ItemType Directory -Force -Path $dist | Out-Null
    if ((Get-Item -LiteralPath (Join-Path $root "build") -ErrorAction SilentlyContinue).LinkType) { throw "Unsafe build directory" }
    $result=& "$root/tools/desktop-distribution.ps1" -Action Stage -Profile Full -Target $release.target -Out $stage -WangExe $wang @apps | ConvertFrom-Json
    if (!$result.ok -or $result.files -ne $payload.Count -or $result.launcher -cne $release.launcher) {
        throw 'Staged desktop and Windows plans differ'
    }
    Assert-BeDesktopTree (Get-BeDesktopPlan -Target $release.target -Profile Full @apps) $stage
    $target=Join-Path $root $release.artifact
    $leaf=Split-Path $target -Leaf
    $archive=Join-Path $run.FullName $leaf
    if ($Msi) {
        Publish-BeWindowsMsi $release $payload $stage $archive $wix
    } else {
        [IO.Compression.ZipFile]::CreateFromDirectory($stage,$archive,[IO.Compression.CompressionLevel]::Optimal,$true)
        $zip=[IO.Compression.ZipFile]::OpenRead($archive)
        try {
            if ($zip.Entries.Count -ne $payload.Count) { throw 'Unexpected portable file count' }
            foreach ($rel in $payload) {
                $entry=$zip.GetEntry("$pkgName/$rel")
                if (!$entry) { throw "Missing portable file: $rel" }
                $stream=$entry.Open()
                try { $hash=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($stream)) }
                finally { $stream.Dispose() }
                if ($hash -ne (Get-FileHash -LiteralPath "$stage/$rel").Hash) { throw "Portable payload mismatch: $rel" }
            }
        } finally { $zip.Dispose() }
    }
    $sha=(Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash
    $sum=Join-Path $run.FullName 'SHA256SUMS.txt'
    "$sha  $leaf" | Set-Content -LiteralPath $sum -Encoding ascii
    [IO.File]::Move($archive,$target,$true)
    [IO.File]::Move($sum,(Join-Path $root $release.checksum),$true)
    "  path   $target"
    "  sha    $sha"
}
finally {
    Pop-Location
    Close-BeRunCache $run
}
