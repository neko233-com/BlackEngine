#requires -Version 7.7
# The portable ZIP and optional MSI share the verified Full desktop payload.
[CmdletBinding()]
param(
    [string]$Version = "",
    [switch]$Msi,
    [switch]$Both,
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
if ($Both -and ($Msi -or $Plan)) {throw 'Use pack-release.ps1 -Plan to inspect both formats'}
if ($Plan) { $release | ConvertTo-Json -Depth 5 -Compress; return }
$null=& "$root/tools/verify-wang-toolchain.ps1" -Root $root
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') {
    throw 'Windows x64 release tooling requires a Windows x64 host.'
}
. "$root/tools/wang.ps1"
. "$root/tools/resolve-gui.ps1"
$selection=Get-BeWindowsPayload $release $root
$apps=@{WithDownloader=$release.withDownloader;WithModel=$release.withModel}
if ($Version -cne $release.release) { throw "Version mismatch: expected $Version, got $($release.release)" }
$payload=$selection.files
if ($Msi -or $Both) {
    $candidate = Find-BeWixCompiler $root
    if (!$candidate) { throw 'BlackEngine Tools MSI requires WiX 5 or 7.' }
    $wixVersion = "$(Invoke-BeProcess $candidate @('--version') 30)"
    if ($wixVersion -notmatch '^(5|7)\.') { throw "BlackEngine Tools MSI requires WiX 5 or 7, found $wixVersion." }
    $wix = $candidate
}
. "$root/editor/tools/resolve-compiler.ps1"
$wang = Resolve-PublishedEditorCompiler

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
    $formats=@($release)
    if ($Both) { $formats+=Get-BeWindowsReleasePlan -Version $Version -Msi @overrides }
    $sums=foreach ($format in $formats) {
        $target=Join-Path $root $format.artifact
        $leaf=Split-Path $target -Leaf
        $archive=Join-Path $run.FullName $leaf
        if ($format.installer) {
            $null=Publish-BeWindowsMsi $format $payload $stage $archive $wix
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
        "$sha  $leaf"
    }
    $sum=Join-Path $run.FullName 'SHA256SUMS.txt'
    $sums | Set-Content -LiteralPath $sum -Encoding ascii
    foreach ($format in $formats) {
        $target=Join-Path $root $format.artifact
        [IO.File]::Move((Join-Path $run.FullName (Split-Path $target -Leaf)),$target,$true)
        "  path   $target"
    }
    [IO.File]::Move($sum,(Join-Path $root $release.checksum),$true)
    $sums
}
finally {
    Pop-Location
    Close-BeRunCache $run
}
