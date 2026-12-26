#requires -Version 7.5
# Offline host selection tests. Never starts or installs an emulator.
$ErrorActionPreference='Stop'
$root=Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$run=Join-Path $root "build/android-host-test/$([guid]::NewGuid().ToString('N'))"
[void][IO.Directory]::CreateDirectory($run)
function Write-Config([string]$Path,[object]$Value){
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Path))
    [IO.File]::WriteAllText($Path,($Value|ConvertTo-Json -Depth 5 -Compress),[Text.UTF8Encoding]::new($false))
}
function Reject([scriptblock]$Action,[string]$Pattern){
    try{&$Action|Out-Null}catch{if($_.Exception.Message -match $Pattern){return};throw}
    throw "Expected host resolution rejection: $Pattern"
}
try{
    $mumu=Join-Path $run 'MuMuManager.exe'
    $adb=Join-Path $run 'adb.exe'
    $blue=Join-Path $run 'HD-Adb.exe'
    foreach($path in $mumu,$adb,$blue){[IO.File]::WriteAllText($path,'fixture')}
    $config=Join-Path $run '.env_local/android.json'

    Write-Config $config @{schema=1;windows=@{provider='auto';manager=$mumu;adb=$adb;instance=2}}
    $windows=& "$PSScriptRoot/resolve-host.ps1" -Root $run -HostPlatform windows -ConfigPath $config | ConvertFrom-Json -AsHashtable
    if($windows.provider -cne 'mumu' -or $windows.instance -ne 2 -or $windows.manager -cne $mumu){throw 'Windows did not select configured MuMu'}

    Write-Config $config @{schema=1;windows=@{provider='bluestacks';blueStacksAdb=$blue;adb=$adb;serial='127.0.0.1:5555'}}
    $windows=& "$PSScriptRoot/resolve-host.ps1" -Root $run -HostPlatform windows -ConfigPath $config | ConvertFrom-Json -AsHashtable
    if($windows.provider -cne 'bluestacks' -or $windows.serial -cne '127.0.0.1:5555'){throw 'Windows did not select configured BlueStacks'}

    Write-Config $config @{schema=1;macos=@{provider='auto';adb=$adb}}
    $mac=& "$PSScriptRoot/resolve-host.ps1" -Root $run -HostPlatform macos -ConfigPath $config | ConvertFrom-Json -AsHashtable
    if($mac.provider -cne 'bluestacks' -or $mac.host -cne 'macos' -or
       $mac.sdk -cne (Join-Path $run '.env_local/android/toolchain/sdk')){throw 'macOS did not select BlueStacks with the local managed SDK'}

    Write-Config $config @{schema=1;macos=@{provider='android-studio'}}
    Reject {& "$PSScriptRoot/resolve-host.ps1" -Root $run -HostPlatform macos -ConfigPath $config} 'Supported local Android hosts'
    Write-Config $config @{schema=1;windows=@{provider='qemu'}}
    Reject {& "$PSScriptRoot/resolve-host.ps1" -Root $run -HostPlatform windows -ConfigPath $config} 'Supported local Android hosts'
    [IO.File]::WriteAllText($config,'{bad json')
    Reject {& "$PSScriptRoot/resolve-host.ps1" -Root $run -HostPlatform macos -ConfigPath $config} 'Invalid'
    [ordered]@{ok=$true;checks=6;hosts=@('windows-mumu','windows-bluestacks','macos-bluestacks');officialEmulator=$false;qemu=$false}|ConvertTo-Json -Compress
}finally{
    if(Test-Path -LiteralPath $run){Remove-Item -LiteralPath $run -Recurse -Force}
}
