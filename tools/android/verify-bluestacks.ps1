#requires -Version 7.5
using namespace System.Security.Cryptography
# Install and verify a BlackEngine APK on the running BlueStacks Air (macOS)
# emulator. Never uses MuMu or the Android Studio emulator.
param(
    [Parameter(Mandatory)][string]$Apk,
    [string]$Package = '',
    [switch]$AllowStatic,
    [switch]$Game,
    [switch]$Sprites,
    [switch]$WebRuntime,
    [string]$Label = '',
    [int]$VersionCode = 0,
    [string]$VersionName = '',
    [string]$Sdk=$env:ANDROID_HOME,
    [string]$Adb='',
    [string]$DeviceSerial='',
    [string[]]$KeyboardMap = @(),
    [string]$OutDir = ''
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
if (!$Sdk) { $Sdk=$env:ANDROID_SDK_ROOT }
if (!$Sdk) { $Sdk=Join-Path $HOME 'Library/Android/sdk' }
$Sdk=(Get-Item -LiteralPath $Sdk -Force).FullName
if (!$OutDir) { $OutDir = Join-Path $root "build/bluestacks-verify/$([guid]::NewGuid().ToString('N'))" }
[void][IO.Directory]::CreateDirectory($OutDir)
$apkItem = Get-Item -LiteralPath $Apk -Force
if ($apkItem.Length -lt 4096 -or $apkItem.Length -gt 512MB) { throw 'APK size out of range' }
$adb = if($Adb){$Adb}else{Join-Path $Sdk 'platform-tools/adb'}
if (!(Test-Path -LiteralPath $adb -PathType Leaf)) { throw "ADB unavailable in Android SDK: $adb" }
$blue=if($DeviceSerial){
    $connect=& $adb connect $DeviceSerial 2>&1
    if($LASTEXITCODE -and !$connect){throw 'Configured BlueStacks ADB connection failed'}
    $model=(& $adb -s $DeviceSerial shell getprop ro.product.model 2>$null) -join ''
    $release=(& $adb -s $DeviceSerial shell getprop ro.build.version.release 2>$null) -join ''
    [pscustomobject]@{device=$DeviceSerial;instance='configured';model=$model;release=$release}
}else{
    & "$PSScriptRoot/bluestacks-device.ps1" -Adb $adb | ConvertFrom-Json
}
$serial = $blue.device
function Device([string[]]$AdbArgs) {
    $out = & $adb -s $serial @AdbArgs 2>&1
    if ($LASTEXITCODE) { throw "ADB failed ($($AdbArgs -join ' ')): $($out -join ' ')" }
    return $out
}
# Native gameplay APKs reject WebView; the explicitly selected local WebRuntime
# must contain the exact package assets and no network permission.
$zip = [IO.Compression.ZipFile]::OpenRead($apkItem.FullName)
try {
    $dex = $zip.Entries | Where-Object { $_.FullName -like 'classes*.dex' }
    if (!$dex) { throw 'APK has no classes.dex' }
    $sawWebView=$false
    foreach ($entry in $dex) {
        $stream = $entry.Open()
        try {
            $ms = [IO.MemoryStream]::new()
            $stream.CopyTo($ms)
            $text = [Text.Encoding]::ASCII.GetString($ms.ToArray())
            if ($text.Contains('android/webkit/WebView')) { $sawWebView=$true }
            if (!$WebRuntime -and ($sawWebView -or $text.Contains('org/chromium'))) {
                throw "WebView reference in $($entry.FullName)"
            }
        } finally { $stream.Dispose() }
    }
    if ($WebRuntime) {
        if (!$sawWebView) { throw 'WebRuntime APK has no Android WebView shell' }
        foreach ($name in 'assets/site/index.html','assets/site/player.mjs','assets/site/game.mjs','assets/site/gameplay.wasm') {
            if (!$zip.GetEntry($name)) { throw "WebRuntime APK is missing $name" }
        }
    }
} finally { $zip.Dispose() }
$aapt = Join-Path $Sdk 'build-tools/35.0.0/aapt2'
if ($WebRuntime) {
    if (!(Test-Path -LiteralPath $aapt -PathType Leaf)) { throw 'aapt2 unavailable for WebRuntime permission check' }
    $permissions = & $aapt dump badging $apkItem.FullName
    if ($LASTEXITCODE -or ($permissions -match 'android.permission.INTERNET')) {
        throw 'Offline WebRuntime APK must not request INTERNET permission'
    }
}
if (!$Package) {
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
    if ($WebRuntime -and $logs -match 'BlackEngine frame rendered') { break }
    if (!$WebRuntime -and $logs -match 'BE4|Wang|frame|init|ready') { break }
    Start-Sleep -Milliseconds 500
} while ([datetime]::UtcNow -lt $deadline)
if ($WebRuntime -and !($logs -match 'BlackEngine frame rendered')) {
    throw "BlueStacks Air Web player did not render a frame: $($logs -join ' ')"
}
if (!$AllowStatic -and !$WebRuntime -and !($logs -match 'BE4|Wang|frame')) {
    throw "BlueStacks Air app produced no BlackEngine logs: $($logs -join ' ')"
}
if ($WebRuntime) {
    $null=Device @('shell','input','keyevent','4')
    $deadline=[datetime]::UtcNow.AddSeconds(5)
    do {
        $logs=@(Device @('logcat','-d',"--pid=$appPid",'-s','BlackEngine:I') | Where-Object { $_ })
        if ($logs -match 'Android Back control "paused"') { break }
        Start-Sleep -Milliseconds 250
    } while ([datetime]::UtcNow -lt $deadline)
    if (!($logs -match 'Android Back control "paused"')) { throw "Android Back did not enter gameplay pause: $($logs -join ' ')" }
    if (!(Device @('shell','pidof',$Package))) { throw 'Android Back closed the Web player' }
    $null=Device @('shell','input','tap','640','410')
    $deadline=[datetime]::UtcNow.AddSeconds(5)
    do {
        $logs=@(Device @('logcat','-d',"--pid=$appPid",'-s','BlackEngine:I') | Where-Object { $_ })
        if ($logs -match 'Web BlackEngine pause state: running') { break }
        Start-Sleep -Milliseconds 250
    } while ([datetime]::UtcNow -lt $deadline)
    if (!($logs -match 'Web BlackEngine pause state: running')) { throw "Pause overlay touch did not resume gameplay: $($logs -join ' ')" }
}
$shot = Join-Path $OutDir 'bluestacks.png'
$capture=[Diagnostics.Process]::new()
$capture.StartInfo.FileName=$adb
foreach ($argument in @('-s',$serial,'exec-out','screencap','-p')) { $capture.StartInfo.ArgumentList.Add($argument) }
$capture.StartInfo.UseShellExecute=$false
$capture.StartInfo.RedirectStandardOutput=$true
$capture.StartInfo.RedirectStandardError=$true
if (!$capture.Start()) { throw 'Cannot start BlueStacks screenshot capture' }
$shotStream=[IO.File]::Create($shot)
try {
    $capture.StandardOutput.BaseStream.CopyTo($shotStream)
    $shotStream.Flush($true)
} finally { $shotStream.Dispose() }
$captureError=$capture.StandardError.ReadToEnd()
$capture.WaitForExit()
if ($capture.ExitCode -or !(Test-Path -LiteralPath $shot) -or (Get-Item -LiteralPath $shot).Length -lt 128) {
    throw "BlueStacks screenshot failed: $captureError"
}
$bmpPath = Join-Path $OutDir 'bluestacks-samples.bmp'
$sips = '/usr/bin/sips'
if (!(Test-Path -LiteralPath $sips -PathType Leaf)) { throw 'sips unavailable for BlueStacks screenshot sampling' }
$convert = & $sips -s format bmp $shot --out $bmpPath 2>&1
if ($LASTEXITCODE) { throw "Cannot convert BlueStacks screenshot: $($convert -join ' ')" }
$bmp=[IO.File]::ReadAllBytes($bmpPath)
if ($bmp.Length -lt 54 -or $bmp[0] -ne 0x42 -or $bmp[1] -ne 0x4d) { throw 'Invalid BMP screenshot sample' }
$pixelOffset=[BitConverter]::ToInt32($bmp,10)
$width=[BitConverter]::ToInt32($bmp,18)
$rawHeight=[BitConverter]::ToInt32($bmp,22)
$bits=[BitConverter]::ToUInt16($bmp,28)
$height=[Math]::Abs($rawHeight)
if ($pixelOffset -lt 54 -or $width -lt 1 -or $height -lt 1 -or $bits -notin 24,32) { throw 'Unsupported BMP screenshot format' }
$bytesPerPixel=[int]($bits/8)
$stride=[int](([Math]::Ceiling(($width*$bytesPerPixel)/4))*4)
$nonBlack = 0
$pixelLimit=$pixelOffset+$stride*$height
if ($pixelLimit -gt $bmp.Length) { throw 'Truncated BMP screenshot sample' }
for ($y = 0; $y -lt $height; $y += 8) {
    $row=if ($rawHeight -lt 0) { $y } else { $height-1-$y }
    for ($x = 0; $x -lt $width; $x += 8) {
        $offset=$pixelOffset+$row*$stride+$x*$bytesPerPixel
        $blue=$bmp[$offset]
        $green=$bmp[$offset+1]
        $red=$bmp[$offset+2]
        if ($red+$green+$blue -gt 24) { $nonBlack++ }
    }
}
Remove-Item -LiteralPath $bmpPath -Force
if ($nonBlack -lt 16) { throw "BlueStacks Air screenshot is blank ($nonBlack lit samples)" }
$report = [ordered]@{
    ok = $true; device = $serial; instance = $blue.instance; model = $blue.model;
    release = $blue.release; package = $Package; component = $component;
    webRuntime = $WebRuntime.IsPresent; apkSha256 = (Get-FileHash -LiteralPath $apkItem.FullName -Algorithm SHA256).Hash.ToLowerInvariant();
    nonBlackSamples = $nonBlack; logLines = $logs.Count; screenshot = $shot;
    interactions = $(if ($WebRuntime) {
        [ordered]@{ frameRendered = [bool]($logs -match 'BlackEngine frame rendered');
            androidBackPaused = [bool]($logs -match 'Android Back control "paused"');
            resumeTouched = [bool]($logs -match 'Web BlackEngine pause state: running') }
    } else { $null });
    interactionLog = @($logs | ForEach-Object { "$_" });
}
[IO.File]::WriteAllText((Join-Path $OutDir 'report.json'), ($report | ConvertTo-Json -Depth 4))
$report | ConvertTo-Json -Compress
