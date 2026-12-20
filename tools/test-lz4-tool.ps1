#requires -Version 7.5
# Host-native LZ4 CLI regression (Mac/Linux/Windows PowerShell).
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
. "$PSScriptRoot/lz4-fixtures.ps1"
$root = Split-Path -Parent $PSScriptRoot
$wang = Get-Wang
$out = Join-Path $root 'build/lz4-tool-host/blackengine'
if ($IsWindows) { $out += '.exe' }
$env:WANG_BUILD_JOBS = $env:WANG_BUILD_JOBS
& $wang build-bin (Join-Path $root 'src/tools/Lz4Codec.wang') --no-plugins -o (Split-Path -Parent $out) | Out-Host
if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $out -PathType Leaf)) { throw 'Failed to build Lz4Codec' }
$fx = New-Lz4Fixture $root
$compress = @(& $out compress $fx.InputRel $fx.PackedRel 2>&1) -join "`n"
if ($LASTEXITCODE -ne 0) { throw "LZ4 compress failed: $compress" }
Assert-Lz4PackedSummary $compress $fx
$packedSha = (Get-FileHash -LiteralPath (Join-Path $root $fx.PackedRel) -Algorithm SHA256).Hash.ToLowerInvariant()
if ($packedSha -cne $fx.PackedSha256) { throw "Packed digest mismatch: $packedSha" }
$decompress = @(& $out decompress $fx.PackedRel $fx.DecodedRel 1048576 2>&1) -join "`n"
if ($LASTEXITCODE -ne 0) { throw "LZ4 decompress failed: $decompress" }
Assert-Lz4DecodedSummary $decompress $fx
$decodedSha = (Get-FileHash -LiteralPath (Join-Path $root $fx.DecodedRel) -Algorithm SHA256).Hash.ToLowerInvariant()
if ($decodedSha -cne $fx.InputSha256) { throw "Roundtrip digest mismatch: $decodedSha" }
$bad = @(& $out decompress $fx.InputRel $fx.BadOutRel 1048576 2>&1) -join "`n"
if ($LASTEXITCODE -eq 0 -or $bad -notmatch 'Invalid LZ4 block') { throw "Invalid LZ4 block accepted: $bad" }
if (Test-Path -LiteralPath (Join-Path $root $fx.BadOutRel)) { throw 'Invalid LZ4 decode wrote output' }
[ordered]@{
    format = 'blackengine.lz4-test/1'; ok = $true
    exeBytes = (Get-Item -LiteralPath $out).Length
    inputBytes = $fx.InputBytes; packedBytes = $fx.PackedBytes
    packedSha256 = $fx.PackedSha256; roundtripSha256 = $decodedSha; rejections = 1
} | ConvertTo-Json -Compress
