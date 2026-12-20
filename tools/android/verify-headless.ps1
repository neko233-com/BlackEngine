#requires -Version 7.5
<#
.SYNOPSIS
Boot a disposable headless Android emulator, run a small smoke verification, then delete every temporary AVD/cache.

.DESCRIPTION
Requires an installed Android SDK containing platform-tools, emulator, cmdline-tools
and one system image (default: system-images;android-30;aosp_atd;x86_64). The script
always stops the emulator and removes its AVD home and temporary files in finally;
there is deliberately no -Keep switch.

.EXAMPLE
pwsh -NoProfile -File ./tools/android/verify-headless.ps1 -SdkRoot "$PWD/build/android-sdk" -PackagePath "$PWD/dist/game.zip"
#>
[CmdletBinding()]
param(
    [string]$SdkRoot = $(if ($env:ANDROID_SDK_ROOT) { $env:ANDROID_SDK_ROOT } else { '' }),
    [string]$SystemImage = 'system-images;android-30;aosp_atd;x86_64',
    [string]$PackagePath = '',
    [int]$BootTimeoutSeconds = 420,
    [string]$TempRoot = '',
    [string]$AvdManager = '',
    [string]$JavaHome = ''
)

$ErrorActionPreference = 'Stop'
if (!$SdkRoot) { throw 'Pass -SdkRoot or set ANDROID_SDK_ROOT' }
$SdkRoot = [IO.Path]::GetFullPath($SdkRoot)
function Find-Tool([string[]]$Names) {
    foreach ($name in $Names) {
        $hit = Get-ChildItem -Path $SdkRoot -Recurse -File -Filter $name -ErrorAction SilentlyContinue |
            Where-Object { $_.FullName -notmatch '[\\/](sources|system-images|qemu)[\\/]' } |
            Sort-Object { $_.FullName.Length } | Select-Object -First 1
        if ($hit) { return $hit.FullName }
    }
    throw "Android tool not found under $SdkRoot : $($Names -join ', ')"
}
$isWindowsHost = $IsWindows -or $env:OS -eq 'Windows_NT'
$adb = if ($isWindowsHost) { Find-Tool @('adb.exe','adb') } else { Find-Tool @('adb') }
$emulator = if ($isWindowsHost) { Find-Tool @('emulator.exe','emulator') } else { Find-Tool @('emulator') }
$avdmanager = if ($AvdManager) { (Resolve-Path $AvdManager).Path } elseif ($isWindowsHost) { Find-Tool @('avdmanager.bat','avdmanager') } else { Find-Tool @('avdmanager') }

$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
if (!$TempRoot) {
    # Emulator disk locking may fail on network/shared project filesystems. Use a
    # short-lived local temp root and always delete it below.
    $TempRoot = Join-Path ([IO.Path]::GetTempPath()) ("be-android-headless-" + [guid]::NewGuid().ToString('N'))
}
$TempRoot = [IO.Path]::GetFullPath($TempRoot)
$avdHome = Join-Path $TempRoot 'avd'
$tmpDir = Join-Path $TempRoot 'tmp'
$log = Join-Path $TempRoot 'emulator.log'
$avdName = 'be_headless_' + [guid]::NewGuid().ToString('N').Substring(0, 10)
$serial = $null
$proc = $null
$report = [ordered]@{
    ok = $false; format = 'be.android-headless/1'; systemImage = $SystemImage
    avd = $avdName; cleaned = $false
}

function Invoke-Adb([string[]]$Arguments, [switch]$AllowFail) {
    $old = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $output = & $adb @Arguments 2>&1 | Out-String
        $code = $LASTEXITCODE
    } finally { $ErrorActionPreference = $old }
    if ($code -ne 0 -and !$AllowFail) { throw "adb $($Arguments -join ' ') failed ($code): $output" }
    return [pscustomobject]@{ Code = $code; Output = $output.Trim() }
}

try {
    New-Item -ItemType Directory -Force -Path $avdHome, $tmpDir | Out-Null
    if (!$JavaHome -and (Test-Path (Join-Path $SdkRoot 'jre17/bin/java'))) {
        $JavaHome = Join-Path $SdkRoot 'jre17'
    }
    if ($JavaHome) {
        $env:JAVA_HOME = (Resolve-Path $JavaHome).Path
        $env:PATH = (Join-Path $env:JAVA_HOME 'bin') + [IO.Path]::PathSeparator + $env:PATH
    }
    $env:ANDROID_SDK_ROOT = $SdkRoot
    $env:ANDROID_HOME = $SdkRoot
    $env:ANDROID_AVD_HOME = $avdHome
    $env:ANDROID_EMULATOR_HOME = $TempRoot
    $env:ANDROID_USER_HOME = Join-Path $TempRoot 'android-user'
    if ($IsLinux -and !(Test-Path '/dev/kvm')) { $env:ANDROID_I_WANT_MY_TCG = 'yes' }
    Write-Host "Creating disposable AVD $avdName from $SystemImage"
    $create = 'no' | & $avdmanager create avd -n $avdName -k $SystemImage -d pixel_2 --force 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0) { throw "avdmanager create failed: $create" }
    $cfg = Join-Path $avdHome "$avdName.avd/config.ini"
    if (Test-Path $cfg) {
        $text = Get-Content -Raw $cfg
        $text = $text -replace '(?m)^image\.sysdir\.1=sdk/', 'image.sysdir.1='
        if ($text -notmatch '(?m)^disk\.dataPartition\.size=') {
            $text += "`ndisk.dataPartition.size=1024M`n"
        }
        Set-Content -Path $cfg -Value $text -NoNewline
    }
    $emuArgs = @('-avd', $avdName, '-no-window', '-no-audio', '-no-boot-anim',
        '-no-snapshot', '-gpu', 'swiftshader_indirect', '-no-metrics',
        '-memory', '1536', '-cores', '2')
    if ($IsLinux -and !(Test-Path '/dev/kvm')) { $emuArgs += @('-accel', 'off') }
    $proc = Start-Process -FilePath $emulator -ArgumentList $emuArgs -PassThru -RedirectStandardOutput $log -RedirectStandardError ($log + '.err')
    $deadline = (Get-Date).AddSeconds($BootTimeoutSeconds)
    $online = $false
    while ((Get-Date) -lt $deadline) {
        if ($proc.HasExited) { throw "Emulator exited early ($($proc.ExitCode)): $(Get-Content $log -Tail 10 -ErrorAction SilentlyContinue)" }
        $devices = Invoke-Adb @('devices') -AllowFail
        $line = ($devices.Output -split "`r?`n" | Where-Object { $_ -match '^emulator-\d+\s+device$' } | Select-Object -First 1)
        if ($line) {
            $serial = ($line -split '\s+')[0]
            $boot = Invoke-Adb @('-s', $serial, 'shell', 'getprop', 'sys.boot_completed') -AllowFail
            if ($boot.Code -eq 0 -and $boot.Output.Trim() -eq '1') { $online = $true; break }
        }
        Start-Sleep -Seconds 3
    }
    if (!$online) {
        throw "Emulator did not finish booting within $BootTimeoutSeconds seconds: $(Get-Content $log -Tail 10 -ErrorAction SilentlyContinue)"
    }
    $release = (Invoke-Adb @('-s', $serial, 'shell', 'getprop', 'ro.build.version.release')).Output
    $sdk = (Invoke-Adb @('-s', $serial, 'shell', 'getprop', 'ro.build.version.sdk')).Output
    $abi = (Invoke-Adb @('-s', $serial, 'shell', 'getprop', 'ro.product.cpu.abi')).Output
    $report.serial = $serial
    $report.android = @{ release = $release; sdk = $sdk; abi = $abi }
    if ($PackagePath) {
        $file = (Resolve-Path $PackagePath).Path
        if (!(Test-Path $file -PathType Leaf)) { throw "PackagePath is not a file: $PackagePath" }
        $hostHash = (Get-FileHash -Algorithm SHA256 -Path $file).Hash.ToLowerInvariant()
        $devicePath = '/data/local/tmp/be_headless_package'
        $push = Invoke-Adb @('-s', $serial, 'push', $file, $devicePath)
        $deviceHash = ((Invoke-Adb @('-s', $serial, 'shell', 'sha256sum', $devicePath)).Output -split '\s+')[0].ToLowerInvariant()
        Invoke-Adb @('-s', $serial, 'shell', 'rm', '-f', $devicePath) -AllowFail | Out-Null
        if ($hostHash -ne $deviceHash) { throw "Device SHA-256 mismatch: host=$hostHash device=$deviceHash" }
        $report.package = @{ path = $file; bytes = (Get-Item $file).Length; sha256 = $hostHash; deviceSha256 = $deviceHash }
    }
    $report.bootCompleted = $true
    $report.ok = $true
} finally {
    if ($serial) { Invoke-Adb @('-s', $serial, 'emu', 'kill') -AllowFail | Out-Null }
    if ($proc -and !$proc.HasExited) {
        [void]$proc.WaitForExit(8000)
        if (!$proc.HasExited) { try { $proc.Kill($true) } catch { try { $proc.Kill() } catch {} } }
    }
    if ($serial) { Invoke-Adb @('-s', $serial, 'wait-for-disconnect') -AllowFail | Out-Null }
    Invoke-Adb @('kill-server') -AllowFail | Out-Null
    for ($attempt = 0; $attempt -lt 5 -and (Test-Path $TempRoot); $attempt++) {
        try { Remove-Item -Recurse -Force -LiteralPath $TempRoot -ErrorAction Stop }
        catch { Start-Sleep -Milliseconds 500 }
    }
    $report.cleaned = !(Test-Path $TempRoot)
    if (Test-Path $TempRoot) { Write-Warning "Could not fully remove $TempRoot" }
}
if (!$report.ok) { exit 1 }
$report | ConvertTo-Json -Depth 6