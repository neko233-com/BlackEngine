#requires -Version 7.5
# Cross-compile AsepriteImport for Windows x86_64 from macOS/Linux via Kiri and
# execute it under Wine. Verifies the PE output is byte-identical to the Mac/native fixture.
param(
    [string]$Kiri = '',
    [string]$WangLinux = '',
    [string]$Image = '',
    [switch]$UseHostWang
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot
$cross = Join-Path $PSScriptRoot 'cross-windows.ps1'
$expectedSha = '4ff93496d8ef27655f236281bf9c254b707f054505a6a477feb9650c79ecb723'

function New-CrossParams([hashtable]$Extra) {
    $p = @{ Entry = 'src/tools/AsepriteImport.wang'; OutDir = 'build/cross-windows/aseprite-import' }
    foreach ($k in $Extra.Keys) { $p[$k] = $Extra[$k] }
    if ($Kiri) { $p['Kiri'] = $Kiri }
    if ($WangLinux) { $p['WangLinux'] = $WangLinux }
    if ($Image) { $p['Image'] = $Image }
    if ($UseHostWang) { $p['UseHostWang'] = $true }
    return $p
}

function Assert-True([bool]$Condition, [string]$Message) { if (!$Condition) { throw $Message } }
function Write-Utf8([string]$Path, [string]$Text) {
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Path))
    [IO.File]::WriteAllText($Path, $Text, [Text.UTF8Encoding]::new($false))
}
function Get-FixtureHex {
    $source = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'test-aseprite-import.ps1') -Raw
    $m = [regex]::Match($source, '(?m)^\$hex = ''([0-9a-f]+)''')
    if (!$m.Success) { throw 'Could not read fixture hex from tools/test-aseprite-import.ps1' }
    return $m.Groups[1].Value
}
function Invoke-Cross([hashtable]$Params) {
    $raw = @(& $cross @Params)
    if ($raw.Count -ne 1) { throw "Expected one JSON line from cross-windows.ps1, got $($raw.Count): $($raw -join ' | ')" }
    return ($raw[0] | ConvertFrom-Json -DateKind String)
}

$fixture = Join-Path $root 'build/cross-windows/aseprite-fixture'
if (Test-Path -LiteralPath $fixture) {
    $fixtureItem = Get-Item -LiteralPath $fixture
    if (!($fixtureItem.Attributes -band [IO.FileAttributes]::Directory)) { throw "Fixture path is not a directory: $fixture" }
    if ($fixtureItem.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Refusing linked fixture directory: $fixture" }
    Remove-Item -LiteralPath $fixture -Recurse -Force
}
[void][IO.Directory]::CreateDirectory((Join-Path $fixture 'assets/art'))
Write-Utf8 (Join-Path $fixture 'blackengine.project.json') '{"format":"blackengine.project/1","name":"aseprite-cross-windows-test"}'
$hex = Get-FixtureHex
Assert-True ($hex.Length -eq 478) "Unexpected fixture hex length: $($hex.Length)"
[IO.File]::WriteAllBytes((Join-Path $fixture 'assets/art/hero.aseprite'), [Convert]::FromHexString($hex))

$aseRel = 'build/cross-windows/aseprite-fixture/assets/art/hero.aseprite'
$pngRel = 'build/cross-windows/aseprite-fixture/assets/art/hero.png'
$pngFull = Join-Path $root $pngRel
if (Test-Path -LiteralPath $pngFull) { Remove-Item -LiteralPath $pngFull -Force }

$build = Invoke-Cross (New-CrossParams @{ })
Assert-True ($build.format -ceq 'blackengine.cross-windows/1' -and $build.target -ceq 'x86_64-pc-windows-msvc' -and
    $build.exe -ceq 'build/cross-windows/aseprite-import/blackengine.exe' -and $build.built) "Wrong cross build result: $($build | ConvertTo-Json -Compress)"

$first = Invoke-Cross (New-CrossParams @{ NoBuild = $true; Run = $true; RunArgs = @($aseRel, $pngRel) })
Assert-True ($first.runExitCode -eq 0 -and $first.runOutput -match 'OK 2x2 frames=1 layers=1') "Wrong Windows importer output: $($first.runOutput)"
Assert-True (Test-Path -LiteralPath $pngFull -PathType Leaf) 'Windows output PNG missing'
$bytes = [IO.File]::ReadAllBytes($pngFull)
Assert-True ($bytes.Length -eq 86 -and ($bytes[0..7] -join ',') -ceq '137,80,78,71,13,10,26,10') 'Invalid Windows PNG signature or size'
Assert-True (([int]$bytes[16] -shl 24) -bor ([int]$bytes[17] -shl 16) -bor ([int]$bytes[18] -shl 8) -bor [int]$bytes[19] -eq 2 -and
    ([int]$bytes[20] -shl 24) -bor ([int]$bytes[21] -shl 16) -bor ([int]$bytes[22] -shl 8) -bor [int]$bytes[23] -eq 2) 'Wrong Windows PNG dimensions'
$sha = (Get-FileHash -LiteralPath $pngFull -Algorithm SHA256).Hash.ToLowerInvariant()
Assert-True ($sha -ceq $expectedSha) "Windows PNG digest mismatch: $sha"

$second = Invoke-Cross (New-CrossParams @{ NoBuild = $true; Run = $true; RunArgs = @($aseRel, $pngRel, '0') })
Assert-True ($second.runExitCode -eq 0) "Second Windows import failed: $($second.runOutput)"
Assert-True ((Get-FileHash -LiteralPath $pngFull -Algorithm SHA256).Hash.ToLowerInvariant() -ceq $expectedSha) 'Second Windows import changed PNG'

$bad = Invoke-Cross (New-CrossParams @{ NoBuild = $true; Run = $true; AllowRunFailure = $true; RunArgs = @($aseRel, $pngRel, '9') })
Assert-True ($bad.runExitCode -ne 0 -and $bad.runOutput -match 'Unsupported aseprite frame') "Invalid frame was accepted: exit=$($bad.runExitCode) output=$($bad.runOutput)"
Assert-True ((Get-FileHash -LiteralPath $pngFull -Algorithm SHA256).Hash.ToLowerInvariant() -ceq $expectedSha) 'Failed Windows import modified PNG'

[ordered]@{
    format = 'blackengine.aseprite-windows/1'
    ok = $true
    target = 'x86_64-pc-windows-msvc'
    exe = $build.exe
    exeBytes = $build.exeBytes
    pngBytes = $bytes.Length
    sha256 = $sha
    rejections = 1
} | ConvertTo-Json -Compress

