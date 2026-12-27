#requires -Version 7.5
# Resolve a single ABI 2 payload from the selected Apple release manifest.
param(
    [Parameter(Mandatory)][ValidateSet('device','simulator','macos')][string]$Target,
    [string]$Library,
    [string]$PackageRoot,
    [string]$ReleaseRoot = $env:BE_APPLE_EMBED_RELEASE
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
function Assert-EmbedFile([string]$Path, [string]$Expected) {
    $item = Get-Item -LiteralPath $Path -Force
    if ($item.PSIsContainer -or $item.LinkType -or $item.Length -le 0 -or
        $Expected -notmatch '\A[0-9a-f]{64}\z' -or
        (Get-FileHash -LiteralPath $item.FullName -Algorithm SHA256).Hash -ne $Expected) {
        throw "Apple Embed file mismatch: $Path"
    }
    return $item.FullName
}
if ($PackageRoot) {
    # A source export is self-contained. Never pick a host-side library
    # when an exported payload is incomplete or has changed.
    $platform = @{device='iphoneos';simulator='iphonesimulator'}[$Target]
    if (!$platform) { throw 'An iOS package has no macOS target' }
    $headerPath = Join-Path $PackageRoot 'Player/WangEmbed.h'
    $embed = Join-Path $PackageRoot 'Embed'
    if (!(Test-Path -LiteralPath $embed) -and
        (Get-Content -LiteralPath $headerPath -Raw) -cmatch '(?m)^#define WANG_EMBED_ABI_VERSION 1\s*$') {
        # Historical ABI 1 archives shipped the simulator library in Player.
        if (!$Library) {
            $Library = if ($Target -eq 'simulator') { Join-Path $PackageRoot 'Player/libwang_embed.a' }
                       else { Join-Path $PSScriptRoot '../../../wang/target/aarch64-apple-ios/release/libwang_embed.a' }
        }
        return (Get-Item -LiteralPath $Library -Force).FullName
    }
    $receipt = Get-Item -LiteralPath (Join-Path $embed 'receipt.json') -Force
    if ($receipt.PSIsContainer -or $receipt.LinkType -or $receipt.Length -gt 4096) { throw 'Invalid iOS Embed receipt' }
    $info = Get-Content -LiteralPath $receipt.FullName -Raw | ConvertFrom-Json -AsHashtable
    if ($info.format -cne 'be.ios-embed/1' -or $info.abiVersion -ne 2) { throw 'iOS Embed ABI mismatch' }
    $null = Assert-EmbedFile $headerPath $info.header
    $payload = Assert-EmbedFile "$embed/$platform/libwang_embed.a" $info[$platform]
    if ($Library) { $null = Assert-EmbedFile $Library $info[$platform] }
    return $payload
}
if (!$ReleaseRoot) { $ReleaseRoot = Join-Path $PSScriptRoot '../../../wang/target/be-embed-release-1.0.0' }
$release = Get-Item -LiteralPath $ReleaseRoot -Force
$manifest = Get-Item -LiteralPath (Join-Path $release.FullName 'be-embed-release.json') -Force
if ($manifest.PSIsContainer -or $manifest.LinkType -or $manifest.Length -gt 65536) {
    throw 'Invalid Apple Embed release manifest'
}
$info = Get-Content -LiteralPath $manifest.FullName -Raw | ConvertFrom-Json -AsHashtable -DateKind String
$header = (Get-FileHash -LiteralPath "$PSScriptRoot/WangEmbed.h" -Algorithm SHA256).Hash.ToLowerInvariant()
if ($info.format -cne 'be.apple-embed-release/1' -or $info.abiVersion -ne 2 -or
    $info.headerSha256 -cne $header -or $info.tagCommit -cnotmatch '^[0-9a-f]{40}$' -or
    $info.wangTag -cne "v$($info.wangVersion)") {
    throw 'Apple Embed release ABI, tag or header mismatch'
}
$triple = @{device='aarch64-apple-ios';simulator='aarch64-apple-ios-sim';macos='aarch64-apple-darwin'}[$Target]
$rows = @($info.targets | Where-Object triple -CEQ $triple)
$expected = "$triple/release/libwang_embed.a"
if ($rows.Count -ne 1 -or $rows[0].path -cne $expected -or $rows[0].sha256 -cnotmatch '^[0-9a-f]{64}$') {
    throw "Missing or ambiguous Apple Embed target $triple"
}
if (!$Library) { $Library = Join-Path $release.FullName $expected }
$file = Get-Item -LiteralPath $Library -Force
if ($file.Length -ne $rows[0].bytes) {
    throw "Apple Embed library mismatch for $triple"
}
Assert-EmbedFile $file.FullName $rows[0].sha256
