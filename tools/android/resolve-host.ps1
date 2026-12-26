#requires -Version 7.5
# Resolve only supported, real Android test hosts. Never select Android Studio AVD or QEMU.
[CmdletBinding()]
param(
    [string]$Root=(Split-Path -Parent (Split-Path -Parent $PSScriptRoot)),
    [ValidateSet('auto','windows','macos')][string]$HostPlatform='auto',
    [string]$ConfigPath=''
)
$ErrorActionPreference='Stop'
$Root=[IO.Path]::GetFullPath($Root)
if(!$ConfigPath){$ConfigPath=Join-Path $Root '.env_local/android.json'}
$config=@{}
if(Test-Path -LiteralPath $ConfigPath){
    $file=Get-Item -LiteralPath $ConfigPath -Force
    if($file.PSIsContainer -or $file.LinkType -or $file.Attributes -band [IO.FileAttributes]::ReparsePoint -or $file.Length -gt 8192){
        throw 'Unsafe or oversized .env_local/android.json'
    }
    try{$config=Get-Content -LiteralPath $ConfigPath -Raw | ConvertFrom-Json -AsHashtable -DateKind String}catch{throw 'Invalid .env_local/android.json'}
    if($config.schema -ne 1){throw 'Unsupported local Android host config schema'}
}
if($HostPlatform -ceq 'auto'){$HostPlatform=if($IsWindows){'windows'}elseif($IsMacOS){'macos'}else{'unsupported'}}
if($HostPlatform -notin 'windows','macos'){throw 'Android emulator verification supports Windows (MuMu/BlueStacks) and macOS (BlueStacks Air) only; Android Studio emulators and QEMU are not used.'}
$entry=if($config.ContainsKey($HostPlatform) -and $config[$HostPlatform] -is [Collections.IDictionary]){$config[$HostPlatform]}else{@{}}
$provider=[string]$entry.provider
if(!$provider){$provider='auto'}
$sdk=[string]$entry.sdk
if(!$sdk){$sdk=$env:ANDROID_HOME}
if(!$sdk){$sdk=$env:ANDROID_SDK_ROOT}
if(!$sdk -and $HostPlatform -ceq 'macos'){$sdk=Join-Path $HOME 'Library/Android/sdk'}
$adb=[string]$entry.adb
if(!$adb -and $sdk){$adb=Join-Path $sdk $(if($IsWindows){'platform-tools/adb.exe'}else{'platform-tools/adb'})}
$serial=[string]$entry.serial
$manager=[string]$entry.manager
if(!$manager){$manager=$env:BE_MUMU_MANAGER}
if(!$manager){$manager='C:/IDE/Netease/MuMu/nx_main/MuMuManager.exe'}
$blueAdb=[string]$entry.blueStacksAdb
if(!$blueAdb -and $IsWindows -and $env:ProgramFiles){$blueAdb=Join-Path $env:ProgramFiles 'BlueStacks_nxt/HD-Adb.exe'}
if($HostPlatform -ceq 'windows' -and !$serial){$serial='127.0.0.1:5555'}

if($provider -ceq 'auto'){
    if($HostPlatform -ceq 'macos'){$provider='bluestacks'}
    elseif(Test-Path -LiteralPath $manager -PathType Leaf){$provider='mumu'}
    elseif($blueAdb -and (Test-Path -LiteralPath $blueAdb -PathType Leaf) -and $serial){$provider='bluestacks'}
    else{throw 'No supported Android test host found. Configure MuMu or BlueStacks in .env_local/android.json.'}
}
if($provider -cnotin 'mumu','bluestacks'){throw 'Supported local Android hosts are MuMu and BlueStacks only.'}
if($HostPlatform -ceq 'macos' -and $provider -cne 'bluestacks'){throw 'macOS Android verification uses BlueStacks Air; Android Studio emulator and QEMU are not supported.'}
if($provider -ceq 'mumu'){
    if($HostPlatform -cne 'windows'){throw 'MuMu verification requires Windows.'}
    if(!(Test-Path -LiteralPath $manager -PathType Leaf)){throw "MuMuManager not found; set windows.manager in $ConfigPath"}
    if(!$adb){$candidate=Get-Command adb.exe,adb -ErrorAction SilentlyContinue | Select-Object -First 1; if($candidate){$adb=$candidate.Source}}
    if(!$adb){throw "ADB not found; set windows.adb in $ConfigPath"}
    $instance=if($entry.ContainsKey('instance')){[int]$entry.instance}else{0}
    if($instance -lt 0 -or $instance -gt 999){throw 'MuMu instance must be in 0..999'}
    [ordered]@{ok=$true;host=$HostPlatform;provider=$provider;manager=$manager;instance=$instance;adb=$adb;sdk=$sdk;serial=''} | ConvertTo-Json -Compress
    return
}
if($HostPlatform -ceq 'windows' -and $provider -ceq 'bluestacks'){$adb=$blueAdb}
if($HostPlatform -ceq 'windows' -and !$adb){$adb=$blueAdb}
if(!$adb){throw "ADB not found; set $HostPlatform.adb or ANDROID_HOME in $ConfigPath"}
[ordered]@{ok=$true;host=$HostPlatform;provider=$provider;manager='';instance=-1;adb=$adb;sdk=$sdk;serial=$serial} | ConvertTo-Json -Compress
