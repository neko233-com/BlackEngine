# BlackEngine pack: native binaries + manifest -> versioned zip. No CI.
# Each entry carries its own script:
#   blackengine.exe         hub: platform matrix + deterministic 3D frame
#   blackengine-editor.exe  Unity-style editor shell
#   blackengine-studio.exe  interactive Windows editor (VM, Win32 FFI)
#   blackengine-mario.exe   3D platformer sample
param(
    [string]$Version = ""
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
if (-not $Version) {
    $toml = Get-Content -LiteralPath (Join-Path $root "wang.toml") -Raw
    $m = [regex]::Match($toml, 'version\s*=\s*"([^"]+)"')
    if (-not $m.Success) { throw "version not found in wang.toml" }
    $Version = $m.Groups[1].Value
}

. "$PSScriptRoot/guard.ps1"
$wang = Get-Wang
if ($Version -notmatch '^[0-9a-zA-Z][0-9a-zA-Z.+-]*$') { throw "Invalid package version: $Version" }

$dist = Join-Path $root "dist"
$pkgName = "blackengine-$Version-windows-x64"
$entries = @(
    @{ Src = "src\main.wang";              Out = "build\pack-main";   Exe = "blackengine.exe" },
    @{ Src = "src\editor\run_editor.wang"; Out = "build\pack-editor"; Exe = "blackengine-editor.exe" },
    @{ Src = "src\editor\desktop.wang";    Out = "build\pack-studio"; Exe = "blackengine-studio.exe"; Backend = "vm" }
)
$mario = Join-Path $root "src\game\run_mario.wang"
if (Test-Path -LiteralPath $mario) {
    $entries += @{ Src = "src\game\run_mario.wang"; Out = "build\pack-mario"; Exe = "blackengine-mario.exe" }
}

$run = New-BeRunCache
Push-Location $root
try {
    "pack: $pkgName"
    New-Item -ItemType Directory -Force -Path $dist | Out-Null
    $stage = Join-Path $run.FullName $pkgName
    New-Item -ItemType Directory -Force -Path $stage | Out-Null

    foreach ($e in $entries) {
        $src = Join-Path $root $e.Src
        $out = Join-Path $run.FullName $e.Out
        $reason = $null
        $backend = $e.Backend ?? 'native'
        "  $($e.Src) backend=$backend"
        try {
            Invoke-BeProcess $wang @('build-bin', $src, '--backend', $backend, '--no-plugins', '-o', $out) 600 |
                ForEach-Object {
                    if ($_ -match 'AOT does not support |not available') { $reason = $_ }
                    "  $_"
                }
        } catch {
            if ($backend -ne 'native' -or !$reason -or $_.Exception.Message -notmatch 'failed with exit code') { throw }
            "[blocked] native AOT for $($e.Src): $reason"
            "[fallback] rebuilding with --backend vm (explicit, not silent)"
            Invoke-BeProcess $wang @('build-bin', $src, '--backend', 'vm', '--no-plugins', '-o', $out) 600
        }
        $exe = Get-ChildItem -LiteralPath $out -Filter *.exe | Select-Object -First 1
        if (-not $exe) { throw "no exe produced for $($e.Src)" }
        Copy-Item -LiteralPath $exe.FullName -Destination (Join-Path $stage $e.Exe)
        "  built $($e.Exe)"
    }

    foreach ($f in @("README.md", "AGENTS.md", "wang.toml")) {
        $p = Join-Path $root $f
        if (Test-Path -LiteralPath $p) { Copy-Item -LiteralPath $p -Destination $stage }
    }
    New-Item -ItemType Directory -Force -Path (Join-Path $stage "docs") | Out-Null
    foreach ($d in @("interface-lock.md", "platforms.md", "studio.md")) {
        $p = Join-Path $root "docs\$d"
        if (Test-Path -LiteralPath $p) { Copy-Item -LiteralPath $p -Destination (Join-Path $stage "docs") }
    }

    Copy-Item -LiteralPath (Join-Path $root 'docs/studio') -Destination (Join-Path $stage 'docs') -Recurse
    Copy-Item -LiteralPath "$PSScriptRoot/studio.ps1" -Destination $stage
    $runtimeScripts = New-Item -ItemType Directory -Path (Join-Path $stage 'scripts')
    Copy-Item -LiteralPath "$PSScriptRoot/guard.ps1" -Destination $runtimeScripts.FullName

    $zip = Join-Path $dist "$pkgName.zip"
    $archive = Join-Path $run.FullName "$pkgName.zip"
    Compress-Archive -Path $stage -DestinationPath $archive
    # Test the actual archive from a foreign cwd. Keep smoke caches out of
    # the published tree and let the launcher acquire its own single slot.
    $probe = Join-Path $run.FullName "_smoke"
    Expand-Archive -LiteralPath $archive -DestinationPath $probe
    $installed = Join-Path $probe $pkgName
    Push-Location $probe
    try {
        $hub = Invoke-BeProcess (Join-Path $installed "blackengine.exe") @('--mode','version') 60
        $desktop = & (Join-Path $installed 'studio.ps1') smoke
        if (!($desktop -like 'desktop smoke:*')) { throw "Desktop smoke failed: $desktop" }
        "  $desktop"
    }
    finally { Pop-Location }
    if (!($hub -like 'blackengine *')) { throw "hub did not report version: $hub" }
    "  smoke  $hub"

    Copy-Item -LiteralPath $archive -Destination $zip -Force
    # MSI consumes the expanded directory. Only publish this build's files,
    # keeping other distribution versions and user files out of the archive.
    Copy-Item -LiteralPath $stage -Destination $dist -Recurse -Force

    foreach ($f in Get-ChildItem -LiteralPath $stage -Filter *.exe) {
        $mb = [math]::Round($f.Length / 1MB, 2); if ($mb -lt 0.01) { $mb = 0.01 }
        "  $($f.Name)  $mb MB"
    }
    $zipMb = [math]::Round((Get-Item -LiteralPath $zip).Length / 1MB, 2)
    if ($zipMb -lt 0.01) { $zipMb = 0.01 }
    $sha = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash
    "$sha  $pkgName.zip" | Set-Content -LiteralPath (Join-Path $dist "SHA256SUMS.txt") -Encoding ascii
    "  zip    $zipMb MB"
    "  path   $zip"
    "  sha    $sha"
}
finally {
    Pop-Location
    Close-BeRunCache $run
}
