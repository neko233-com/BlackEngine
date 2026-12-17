# BlackEngine MSI / distribution wrapper (non-engine code, PowerShell only).
#
#   pwsh -NoProfile -File .\tools\msi.ps1 -Player -VerifyInstall
#   pwsh -NoProfile -File .\tools\msi.ps1 -Formats exe,zip,msi
#   pwsh -NoProfile -File .\tools\msi.ps1 -Formats exe,zip
#   pwsh -NoProfile -File .\tools\msi.ps1 -Formats msi -OutDir .\dist\manual
#
# Reads the deterministic manifest + WiX v3 .wxs emitted by src/tools/distribution.wang.
# exe/zip reuse scripts\pack.ps1 unchanged (read-only call). MSI authoring tools are
# probed explicitly; missing tools are a hard [blocked], never a silent downgrade.
param(
    [string]$Formats = "exe,zip",
    [string]$Version = "",
    [int]$Width = 640,
    [int]$Height = 360,
    [int]$Fps = 60,
    [string]$Profile = "release",
    [string]$Platforms = "windows",
    [string]$Features = "",
    [string]$OutDir = "",
    [switch]$SkipPack,
    [switch]$Player,
    [switch]$VerifyInstall
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
if ($Player) {
    foreach ($key in $PSBoundParameters.Keys) {
        if ($key -notin 'Player','Version','OutDir','VerifyInstall') { throw "Unsupported player option: $key" }
    }
    & "$PSScriptRoot/windows/build.ps1" -Version $Version -OutDir $OutDir -VerifyInstall:$VerifyInstall
    return
}
if ($VerifyInstall) { throw "-VerifyInstall requires -Player" }
. "$PSScriptRoot/wang.ps1"
$wang = Get-Wang
$distWang = Join-Path $root "src\tools\distribution.wang"
$pack = Join-Path $root "scripts\pack.ps1"

function Find-AuthoringTool {
    param(
        [string[]]$ExeNames,
        [string[]]$ExtraDirs = @()
    )
    foreach ($n in $ExeNames) {
        $cmd = Get-Command -Name $n -ErrorAction SilentlyContinue
        if ($cmd) { return $cmd.Source }
    }
    $dirs = @()
    if ($env:ProgramFiles) { $dirs += $env:ProgramFiles }
    if (${env:ProgramFiles(x86)}) { $dirs += ${env:ProgramFiles(x86)} }
    if ($env:LOCALAPPDATA) { $dirs += (Join-Path $env:LOCALAPPDATA "Programs") }
    foreach ($d in $ExtraDirs) { if ($d) { $dirs += $d } }
    if (${env:ProgramFiles(x86)}) {
        $wixDirs = Get-ChildItem -LiteralPath ${env:ProgramFiles(x86)} -Directory -Filter "WiX Toolset v3*" -ErrorAction SilentlyContinue
        if ($wixDirs) {
            foreach ($wd in $wixDirs) { $dirs += (Join-Path $wd.FullName "bin") }
        }
    }
    foreach ($d in $dirs) {
        if (-not (Test-Path -LiteralPath $d)) { continue }
        foreach ($n in $ExeNames) {
            $p = Join-Path $d $n
            if (Test-Path -LiteralPath $p) { return $p }
        }
    }
    return ""
}

function Show-Line {
    param([string]$Text)
    $Text | ForEach-Object { $_ }
}

# ---- args ---------------------------------------------------------------------

$raw = @($Formats.Split(",") | ForEach-Object { $_.Trim().ToLowerInvariant() } | Where-Object { $_.Length -gt 0 })
$fmt = @()
foreach ($f in $raw) {
    if ($f -notin @("exe", "zip", "msi")) { throw "unknown format '$f'; expected exe|zip|msi" }
    if ($fmt -notcontains $f) { $fmt += $f }
}
if ($fmt.Count -eq 0) { throw "no formats selected; expected -Formats exe,zip[,msi]" }
$fmtCsv = $fmt -join ","
$wantExe = $fmt -contains "exe"
$wantZip = $fmt -contains "zip"
$wantMsi = $fmt -contains "msi"

if (-not $Version) {
    $toml = Get-Content -LiteralPath (Join-Path $root "wang.toml") -Raw
    $m = [regex]::Match($toml, 'version\s*=\s*"([^"]+)"')
    if (-not $m.Success) { throw "version not found in wang.toml" }
    $Version = $m.Groups[1].Value
}
if ($Version -notmatch '\A[0-9]+(\.[0-9]+){2}(-[a-zA-Z0-9.-]+)?\z') { throw "Invalid version: $Version" }
if ($Profile -notin @("debug", "release")) { throw "profile must be debug|release" }
if (-not (Test-Path -LiteralPath $distWang)) { throw "distribution.wang not found at $distWang" }

# ---- toolchain probe (WiX v3 candle/light, WiX v4 wix, dotnet tool) -----------

$tools = [ordered]@{
    "candle.exe" = Find-AuthoringTool @("candle.exe", "candle")
    "light.exe"  = Find-AuthoringTool @("light.exe", "light")
    "wix.exe"    = Find-AuthoringTool @("wix.exe", "wix")
    "dotnet.exe" = Find-AuthoringTool @("dotnet.exe", "dotnet")
}
$missing = @()
foreach ($k in $tools.Keys) { if (-not $tools[$k]) { $missing += $k } }
$wixAvailable = ([bool]$tools["candle.exe"]) -and ([bool]$tools["light.exe"])
$msiexec = Find-AuthoringTool @("msiexec.exe", "msiexec")

"== distribution / 分发 =="
"  version    : $Version"
"  resolution : ${Width}x${Height}"
"  fps        : $Fps"
"  profile    : $Profile"
"  platforms  : $Platforms"
"  formats    : $fmtCsv"
foreach ($k in $tools.Keys) {
    $state = if ($tools[$k]) { $tools[$k] } else { "MISSING" }
    "  tool       : $k = $state"
}
"  msiexec    : $(if ($msiexec) { $msiexec + ' (installer runtime only, not an authoring tool)' } else { 'MISSING' })"

# ---- deterministic manifest + .wxs via Wang ----------------------------------

$pkg = "blackengine-$Version-windows-x64"
$dest = if (!$OutDir) { Join-Path $root "dist/$pkg/distribution" }
        elseif ([IO.Path]::IsPathRooted($OutDir)) { $OutDir }
        else { Join-Path $root $OutDir }
$run = New-BeRunCache
try {
$work = $run.FullName
$genDir = Join-Path $work "generated"
New-Item -ItemType Directory -Force -Path $genDir | Out-Null

# Wang sandbox root = process cwd, so --out must be relative to $work.
$wa = @(
    "run", $distWang, "--",
    "--version", $Version,
    "--width", "$Width",
    "--height", "$Height",
    "--fps", "$Fps",
    "--profile", $Profile,
    "--platforms", $Platforms,
    "--formats", $fmtCsv,
    "--features", $Features,
    "--wix-available", $(if ($wixAvailable) { "true" } else { "false" }),
    "--out", "generated"
)
Push-Location $work
try {
    Invoke-BeProcess $wang $wa 300 | ForEach-Object { "  $_" }
}
finally { Pop-Location }

$manifestPath = Join-Path $genDir "manifest.txt"
if (-not (Test-Path -LiteralPath $manifestPath)) { throw "manifest.txt not generated" }
$kv = @{}
foreach ($line in (Get-Content -LiteralPath $manifestPath)) {
    if ($line.StartsWith("#")) { continue }
    $idx = $line.IndexOf(":")
    if ($idx -lt 1) { continue }
    $kv[$line.Substring(0, $idx).Trim()] = $line.Substring($idx + 1).Trim()
}
if ($kv["config_ok"] -ne "true") { throw "distribution config rejected: $($kv['wix_status'])" }
# Keep only the two authored distribution files and requested final artifacts.
# The intermediate compiler and WiX output stays in the leased workspace.
New-Item -ItemType Directory -Force -Path $dest | Out-Null
Copy-Item -LiteralPath $manifestPath,(Join-Path $genDir $kv['wxs_source']) -Destination $dest -Force
"  manifest   : $(Join-Path $dest 'manifest.txt')"
"  wxs        : $(Join-Path $dest $kv['wxs_source'])"
"  templates  : $($kv['artifact.exe']) | $($kv['artifact.zip']) | $($kv['artifact.msi'])"
"  selected   : $($kv['payload_count']) artifact(s), sums=$($kv['sha256sums'])"
"  wxs_note   : $($kv['wxs_note'])"

# ---- MSI is a hard gate: never silently skip ----------------------------------

if ($wantMsi -and -not $wixAvailable) {
    "[blocked] MSI authoring toolchain missing: $($missing -join ', ')"
    "  reason     : candle.exe + light.exe required for WiX v3; only msiexec.exe present is an installer runtime"
    "  wxs        : source template emitted but NOT compiled into .msi on this machine"
    "  hint       : install WiX Toolset v3 (candle/light) or WiX v4 (wix/dotnet tool), then rerun"
    exit 2
}

# ---- exe/zip: reuse scripts/pack.ps1 unchanged --------------------------------

$stage = Join-Path $root (Join-Path "dist" $pkg)
if ($wantExe -or $wantZip) {
    if ($SkipPack) {
        "[skip] pack.ps1 skipped by -SkipPack (exe/zip path not executed)"
    }
    else {
        "== pack / 打包 =="
        & $pack -Version $Version 2>&1 | ForEach-Object { "  $_" }
        if (-not (Test-Path -LiteralPath (Join-Path $root "dist\$pkg.zip"))) {
            throw "pack.ps1 did not produce dist\$pkg.zip"
        }
        "  zip        : $(Join-Path $root "dist\$pkg.zip")"
        "  sums       : $(Join-Path $root "dist\SHA256SUMS.txt")"
        "  exe        : $(Join-Path $stage 'blackengine.exe')"
    }
}

# ---- MSI compile path (only reachable when tools exist) -----------------------

if ($wantMsi -and $wixAvailable) {
    "[unverified] MSI compile path not verified on this machine (toolchain was absent during development)"
    "  template   : GUID placeholders PUT-STABLE-GUID-HERE must be replaced before a real build"
    $exeForMsi = Join-Path $stage "blackengine.exe"
    if (-not (Test-Path -LiteralPath $exeForMsi)) {
        $binOut = Join-Path $work "exe"
        Invoke-BeProcess $wang @('build-bin', (Join-Path $root 'src/main.wang'), '--backend', 'native',
            '--no-plugins', '-o', $binOut) 600 | ForEach-Object { "  $_" }
        $built = Get-ChildItem -LiteralPath $binOut -Filter *.exe -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $built) { throw "no exe produced for MSI payload" }
        $exeForMsi = $built.FullName
    }
    Copy-Item -LiteralPath $exeForMsi -Destination (Join-Path $genDir "blackengine.exe") -Force
    $objDir = Join-Path $work "obj"
    New-Item -ItemType Directory -Force -Path $objDir | Out-Null
    & $tools["candle.exe"] -nologo "-out:$objDir\" (Join-Path $genDir $kv["wxs_source"]) 2>&1 | ForEach-Object { "  $_" }
    if ($LASTEXITCODE -ne 0) { throw "candle.exe failed (see output above)" }
    $objs = @(Get-ChildItem -LiteralPath $objDir -Filter *.wixobj -ErrorAction SilentlyContinue)
    if ($objs.Count -eq 0) { throw "candle.exe produced no .wixobj" }
    $msiPath = Join-Path $work $kv["artifact.msi"]
    & $tools["light.exe"] -nologo "-out:$msiPath" $objs.FullName 2>&1 | ForEach-Object { "  $_" }
    if ($LASTEXITCODE -ne 0) { throw "light.exe failed (see output above)" }
    Copy-Item -LiteralPath $msiPath -Destination $dest -Force
    "  msi        : $(Join-Path $dest $kv['artifact.msi'])"
}

# ---- optional copy-out --------------------------------------------------------

if ($OutDir) {
    $copies = @()
    if ($wantZip -and (Test-Path -LiteralPath (Join-Path $root "dist\$pkg.zip"))) { $copies += (Join-Path $root "dist\$pkg.zip") }
    if (Test-Path -LiteralPath (Join-Path $root "dist\SHA256SUMS.txt")) { $copies += (Join-Path $root "dist\SHA256SUMS.txt") }
    if ($wantExe -and (Test-Path -LiteralPath (Join-Path $stage "blackengine.exe"))) { $copies += (Join-Path $stage "blackengine.exe") }
    foreach ($p in $copies) { Copy-Item -LiteralPath $p -Destination $dest -Force }
    "  outdir     : $dest"
}

"== done / 完成 =="
} finally {
    Close-BeRunCache $run
}
exit 0
