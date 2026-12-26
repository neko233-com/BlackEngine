#requires -Version 7.5
# Resolve and connect the running BlueStacks Air (macOS) ADB instance.
param([int]$Port = 0, [string]$Adb = "$HOME/Library/Android/sdk/platform-tools/adb")
$ErrorActionPreference = 'Stop'
if (!$IsMacOS) { throw 'BlueStacks Air device helper targets macOS' }
if (!(Test-Path -LiteralPath $Adb -PathType Leaf)) { throw "ADB missing: $Adb" }
$configDir = Join-Path $HOME 'Library/Application Support/BlueStacks_polar/instances'
if (!(Test-Path -LiteralPath $configDir -PathType Container)) { throw 'BlueStacks Air instances directory missing' }
$instance = ''
if ($Port -le 0) {
    $found = $null
    foreach ($file in Get-ChildItem -LiteralPath $configDir -Filter '*.conf' -File) {
        $text = Get-Content -LiteralPath $file.FullName -Raw
        if ($text -match 'bst\.instance\.([A-Za-z0-9_]+)\.adb_port="([0-9]{2,5})"') {
            $found = @{ instance = $Matches[1]; port = [int]$Matches[2] }
            break
        }
    }
    if (!$found) { throw 'BlueStacks Air adb_port not found in instance config' }
    $instance = $found.instance
    $Port = $found.port
}
$player = @(pgrep -fl 'BlueStacks_polar/bin/player' 2>$null)
if (!$player) { throw 'BlueStacks Air player process not running' }
$device = "127.0.0.1:$Port"
$null = & $Adb connect $device 2>&1
if ($LASTEXITCODE) { throw "ADB connect failed: $device" }
function Device([string[]]$AdbArgs) {
    $out = & $Adb -s $device @AdbArgs 2>&1
    if ($LASTEXITCODE) { throw "ADB failed ($($AdbArgs -join ' ')): $($out -join ' ')" }
    return $out
}
if ((Device @('shell','getprop','sys.boot_completed')) -ne '1') { throw "BlueStacks Air not booted: $device" }
$model = (Device @('shell','getprop','ro.product.model')) -join ''
$release = (Device @('shell','getprop','ro.build.version.release')) -join ''
$manufacturer = (Device @('shell','getprop','ro.product.manufacturer')) -join ''
[ordered]@{ ok = $true; device = $device; instance = $instance; adbPort = $Port;
    model = $model; release = $release; manufacturer = $manufacturer } | ConvertTo-Json -Compress
