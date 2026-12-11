# BlackEngine pack: native binaries + manifest -> versioned zip. No CI.
# Produces three executables because each entry carries its own headless script:
#   blackengine.exe         hub: platform matrix + deterministic 3D frame
#   blackengine-editor.exe  Unity-style editor shell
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

$wang = Join-Path $env:USERPROFILE "Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
if (-not (Test-Path -LiteralPath $wang)) { throw "wang.exe not found at $wang" }

$dist = Join-Path $root "dist"
$pkgName = "blackengine-$Version-windows-x64"
$entries = @(
    @{ Src = "src\main.wang";              Out = "build\pack-main";   Exe = "blackengine.exe" },
    @{ Src = "src\editor\run_editor.wang"; Out = "build\pack-editor"; Exe = "blackengine-editor.exe" }
)
$mario = Join-Path $root "src\game\run_mario.wang"
if (Test-Path -LiteralPath $mario) {
    $entries += @{ Src = "src\game\run_mario.wang"; Out = "build\pack-mario"; Exe = "blackengine-mario.exe" }
}

Push-Location $root
try {
    "pack: $pkgName"
    if (Test-Path -LiteralPath $dist) { Remove-Item -LiteralPath $dist -Recurse -Force }
    $stage = Join-Path $dist $pkgName
    New-Item -ItemType Directory -Force -Path $stage | Out-Null

    foreach ($e in $entries) {
        $src = Join-Path $root $e.Src
        $out = Join-Path $root $e.Out
        $oldEap = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        $log = & $wang build-bin $src --backend native --no-plugins -o $out 2>&1
        $ErrorActionPreference = $oldEap
        if ($LASTEXITCODE -ne 0) {
            $reason = ($log | Where-Object { $_ -match 'does not support builtin|not available' } | Select-Object -First 1)
            "[blocked] native AOT for $($e.Src): $reason"
            "[fallback] rebuilding with --backend vm (explicit, not silent)"
            $log = & $wang build-bin $src --backend vm --no-plugins -o $out 2>&1
            if ($LASTEXITCODE -ne 0) { $log | ForEach-Object { "  $_" }; throw "build-bin vm fallback failed for $($e.Src)" }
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
    foreach ($d in @("interface-lock.md", "platforms.md")) {
        $p = Join-Path $root "docs\$d"
        if (Test-Path -LiteralPath $p) { Copy-Item -LiteralPath $p -Destination (Join-Path $stage "docs") }
    }

    # smoke: run the hub from a foreign cwd, no repo paths on the command line
    $probe = Join-Path $dist "_smoke"
    New-Item -ItemType Directory -Force -Path $probe | Out-Null
    Push-Location $probe
    $hub = & (Join-Path $stage "blackengine.exe") version 2>&1
    $code = $LASTEXITCODE
    Pop-Location
    if ($code -ne 0) { throw "hub smoke failed: $hub" }
    $frame = $hub | Where-Object { $_ -like "frame:*" } | Select-Object -First 1
    "  smoke  $frame"

    $zip = Join-Path $dist "$pkgName.zip"
    Compress-Archive -Path $stage -DestinationPath $zip -Force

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
}
