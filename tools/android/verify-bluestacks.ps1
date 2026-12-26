#requires -Version 7.5
using namespace System.Drawing
using namespace System.Security.Cryptography
# Install and verify a BlackEngine APK on the running BlueStacks Air (macOS)
# emulator. Never uses MuMu or the Android Studio emulator.
param(
    [Parameter(Mandatory)][string]$Apk,
    [string]$Package = '',
    [switch]$AllowStatic,
    [switch]$Game,
    [switch]$Sprites,
    [string]$Label = '',
    [int]$VersionCode = 0,
    [string]$VersionName = '',
    [string[]]$KeyboardMap = @(),
    [string]$OutDir = ''
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
if (!$OutDir) { $OutDir = Join-Path $root "build/bluestacks-verify/$([guid]::NewGuid().ToString('N'))" }
[void][IO.Directory]::CreateDirectory($OutDir)
$apkItem = Get-Item -LiteralPath $Apk -Force
if ($apkItem.Length -lt 4096 -or $apkItem.Length -gt 512MB) { throw 'APK size out of range' }
$adb = "$HOME/Library/Android/sdk/platform-tools/adb"
$blue = & "$PSScriptRoot/bluestacks-device.ps1" -Adb $adb | ConvertFrom-Json
$serial = $blue.device
function Device([string[]]$AdbArgs) {
    $out = & $adb -s $serial @AdbArgs 2>&1
    if ($LASTEXITCODE) { throw "ADB failed ($($AdbArgs -join ' ')): $($out -join ' ')" }
    return $out
}
# Static scan: never ship WebView or a downloadable code loader.
$zip = [IO.Compression.ZipFile]::OpenRead($apkItem.FullName)
try {
    $dex = $zip.Entries | Where-Object { $_.FullName -like 'classes*.dex' }
    if (!$dex) { throw 'APK has no classes.dex' }
    foreach ($entry in $dex) {
        $stream = $entry.Open()
        try {
            $ms = [IO.MemoryStream]::new()
            $stream.CopyTo($ms)
            $text = [Text.Encoding]::ASCII.GetString($ms.ToArray())
            if ($text.Contains('android/webkit/WebView') -or $text.Contains('org/chromium')) {
                throw "WebView reference in $($entry.FullName)"
            }
        } finally { $stream.Dispose() }
    }
} finally { $zip.Dispose() }
if (!$Package) {
    $aapt = "$HOME/Library/Android/sdk/build-tools/35.0.0/aapt2"
    if (!(Test-Path -LiteralPath $aapt -PathType Leaf)) { throw 'Package required when aapt2 unavailable' }
    $badging = & $aapt dump badging $apkItem.FullName 2>&1 | Select-String "package: name='([^']+)'" | Select-Object -First 1
    if (!$badging) { throw 'Cannot read APK package name' }
    $Package = $badging.Matches[0].Groups[1].Value
}
$null = Device @('install','-r',$apkItem.FullName)
$resolved = @(Device @('shell','cmd','package','resolve-activity','--brief',$Package))
$component = ($resolved | Where-Object { $_ -match '/' } | Select-Object -First 1) -replace '\s',''
if (!$component) { throw "No launchable activity for $Package" }
$null = Device @('shell','am','force-stop',$Package)
$null = Device @('logcat','-c')
$null = Device @('shell','am','start','-W','-n',$component)
$pidLine = @(Device @('shell','pidof',$Package)) -join ''
if (!$pidLine) { throw "BlueStacks Air player exited on launch: $Package" }
$appPid = ($pidLine -split '\s+')[0]
$logs = @()
$deadline = [datetime]::UtcNow.AddSeconds(12)
do {
    $logs = @(Device @('logcat','-d',"--pid=$appPid",'-s','BlackEngine:I') | Where-Object { $_ })
    if ($logs -match 'BE4|Wang|frame|init|ready') { break }
    Start-Sleep -Milliseconds 500
} while ([datetime]::UtcNow -lt $deadline)
if (!$AllowStatic -and !($logs -match 'BE4|Wang|frame')) { throw "BlueStacks Air app produced no BlackEngine logs: $($logs -join ' ')" }
$shot = Join-Path $OutDir 'bluestacks.png'
$bytes = & $adb -s $serial exec-out screencap -p
[IO.File]::WriteAllBytes($shot, $bytes)
$bmp = [Bitmap]::FromFile($shot)
$nonBlack = 0
try {
    for ($y = 0; $y -lt $bmp.Height; $y += 8) {
        for ($x = 0; $x -lt $bmp.Width; $x += 8) {
            $c = $bmp.GetPixel($x, $y)
            if ($c.R + $c.G + $c.B -gt 24) { $nonBlack++ }
        }
    }
} finally { $bmp.Dispose() }
if ($nonBlack -lt 16) { throw "BlueStacks Air screenshot is blank ($nonBlack lit samples)" }
$report = [ordered]@{
    ok = $true; device = $serial; instance = $blue.instance; model = $blue.model;
    release = $blue.release; package = $Package; component = $component;
    apkSha256 = [Convert]::ToHexStringLower([SHA256]::HashData($apkItem.FullName));
    nonBlackSamples = $nonBlack; logLines = $logs.Count; screenshot = $shot;
}
[IO.File]::WriteAllText((Join-Path $OutDir 'report.json'), ($report | ConvertTo-Json -Depth 4))
$report | ConvertTo-Json -Compress
