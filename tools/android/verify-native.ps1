#requires -Version 7.5
# Install and verify the native Vulkan/Wang Embed APK on a configured Windows BlueStacks device.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Apk,
    [Parameter(Mandatory)][string]$Package,
    [Parameter(Mandatory)][string]$Adb,
    [Parameter(Mandatory)][string]$Serial,
    [string]$Sdk='',
    [string]$Label='',
    [int]$VersionCode=0,
    [string]$VersionName='',
    [switch]$AllowStatic,
    [string]$OutDir=''
)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/build-tooling/vulkan-package.ps1"
if(!$IsWindows){throw 'Windows native Android verification uses verify-mumu.ps1 or macOS verify-bluestacks.ps1 instead'}
if($Package -cnotmatch '\A[a-zA-Z][a-zA-Z0-9_]*(\.[a-zA-Z][a-zA-Z0-9_]*)+\z'){throw 'Invalid Android package identity'}
$root=Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
if(!$Sdk){$Sdk=Join-Path $root '.env_local/android/toolchain/sdk'}
$Sdk=[IO.Path]::GetFullPath($Sdk)
$Adb=(Get-Item -LiteralPath $Adb -Force).FullName
$apkItem=Get-Item -LiteralPath $Apk -Force
if($apkItem.PSIsContainer -or $apkItem.LinkType -or ($apkItem.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
   $apkItem.Length -lt 4096 -or $apkItem.Length -gt 512MB){throw 'Invalid or linked Android APK'}
if(!$OutDir){$OutDir=Join-Path $root "build/android-native-verify/$([guid]::NewGuid().ToString('N'))"}
[void][IO.Directory]::CreateDirectory($OutDir)
$aapt=Join-Path $Sdk 'build-tools/35.0.0/aapt2.exe'
if(!(Test-Path -LiteralPath $aapt -PathType Leaf) -or !(Test-Path -LiteralPath $Adb -PathType Leaf)){throw 'Managed AAPT2 or ADB is missing'}

function Assert-NativeElf([IO.Compression.ZipArchive]$Archive,[string]$Name,[int]$Machine){
    $entry=$Archive.GetEntry($Name)
    if(!$entry -or $entry.Length -gt 128MB){throw "Missing or oversized native Android library: $Name"}
    $stream=$entry.Open();$memory=[IO.MemoryStream]::new()
    try{$stream.CopyTo($memory)}finally{$stream.Dispose()}
    $bytes=$memory.ToArray();$memory.Dispose()
    if($bytes.Length -lt 64 -or $bytes[0] -ne 0x7f -or $bytes[1] -ne 0x45 -or $bytes[2] -ne 0x4c -or $bytes[3] -ne 0x46 -or
       $bytes[4] -ne 2 -or $bytes[5] -ne 1 -or [BitConverter]::ToUInt16($bytes,18) -ne $Machine){throw "Invalid Android ELF identity: $Name"}
    $phoff=[BitConverter]::ToInt64($bytes,32);$stride=[BitConverter]::ToUInt16($bytes,54);$count=[BitConverter]::ToUInt16($bytes,56)
    if($phoff -lt 64 -or $stride -lt 56 -or $phoff+$stride*$count -gt $bytes.Length){throw "Invalid Android ELF program header table: $Name"}
    $loads=0
    for($i=0;$i -lt $count;$i++){
        $offset=[int]($phoff+$i*$stride)
        if([BitConverter]::ToUInt32($bytes,$offset) -ne 1){continue}
        $align=[BitConverter]::ToInt64($bytes,$offset+48)
        $fileOffset=[BitConverter]::ToInt64($bytes,$offset+8);$virtual=[BitConverter]::ToInt64($bytes,$offset+16)
        if($align -lt 16384 -or (($align -band ($align-1)) -ne 0) -or (($fileOffset-$virtual)%$align -ne 0)){
            throw "Android native library is not aligned for 16 KB pages: $Name"
        }
        $loads++
    }
    if(!$loads){throw "Android native library has no load segments: $Name"}
}

$zip=[IO.Compression.ZipFile]::OpenRead($apkItem.FullName)
try{
    Assert-VulkanPackage $zip
    $names=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach($entry in $zip.Entries){if(!$names.Add($entry.FullName)){throw "Duplicate APK entry: $($entry.FullName)"}}
    foreach($name in 'classes.dex','assets/modules/gameplay.wanglib','assets/player.identity.json'){if(!$zip.GetEntry($name)){throw "Native APK is missing $name"}}
    $dex=$zip.GetEntry('classes.dex');$stream=$dex.Open();$memory=[IO.MemoryStream]::new()
    try{$stream.CopyTo($memory)}finally{$stream.Dispose()}
    $text=[Text.Encoding]::ASCII.GetString($memory.ToArray());$memory.Dispose()
    if($text.Contains('android/webkit/WebView') -or $text.Contains('org/chromium')){throw 'Android APK still contains WebView code'}
    $record=$zip.GetEntry('assets/player.identity.json');$reader=[IO.StreamReader]::new($record.Open())
    try{$identity=$reader.ReadToEnd()|ConvertFrom-Json -AsHashtable -DateKind String}finally{$reader.Dispose()}
    if($identity.applicationId -cne $Package -or ($Label -and $identity.title -cne $Label) -or
       ($VersionCode -gt 0 -and $identity.build -ne $VersionCode) -or ($VersionName -and $identity.version -cne $VersionName)){
        throw 'APK identity does not match the project'
    }
    Assert-NativeElf $zip 'lib/x86_64/libblackengine.so' 62
    Assert-NativeElf $zip 'lib/x86_64/libwang_embed.so' 62
    Assert-NativeElf $zip 'lib/arm64-v8a/libblackengine.so' 183
    Assert-NativeElf $zip 'lib/arm64-v8a/libwang_embed.so' 183
}finally{$zip.Dispose()}

function Device([string[]]$Arguments){
    $output=& $Adb -s $Serial @Arguments 2>&1
    if($LASTEXITCODE){throw "ADB failed: $($Arguments -join ' ') ($LASTEXITCODE): $($output -join ' ')"}
    return $output
}
$connected=& $Adb connect $Serial 2>&1
if($LASTEXITCODE -and !(($connected -join ' ') -match 'already connected')){throw "BlueStacks ADB connect failed: $($connected -join ' ')"}
$model=(Device @('shell','getprop','ro.product.model') -join '').Trim()
$release=(Device @('shell','getprop','ro.build.version.release') -join '').Trim()
if(!$model -or !$release){throw 'Configured BlueStacks device is unavailable'}
$badging=& $aapt dump badging $apkItem.FullName 2>&1
if($LASTEXITCODE -or !($badging -match "package: name='$([regex]::Escape($Package))'")){throw 'AAPT2 could not verify the native APK package'}
Device @('install','-r',$apkItem.FullName)|Out-Null
$resolved=@(Device @('shell','cmd','package','resolve-activity','--brief',$Package))
$component=($resolved|Where-Object {$_ -match '/'}|Select-Object -First 1) -replace '\s',''
if(!$component){throw "No launchable Android activity for $Package"}
Device @('shell','am','force-stop',$Package)|Out-Null
Device @('shell','am','start','-W','-n',$component)|Out-Null
$pidLine=(@(Device @('shell','pidof',$Package)) -join '').Trim()
if(!$pidLine){throw "Native Android player exited on launch: $Package"}
$appPid=($pidLine -split '\s+')[0]
$deadline=[DateTime]::UtcNow.AddSeconds(20);$logs=@();$ready=$false
do{
    $logs=@(Device @('logcat','-d',"--pid=$appPid",'-s','BlackEngine:I')|Where-Object {$_})
    $ready=($logs -match 'Wang Embed WBC gameplay ready') -and
        ($logs -match 'Vulkan 1\.0 renderer=\S') -and
        ($logs -match 'frames=120 .*size=[1-9]\d*x[1-9]\d*')
    if($ready){break}
    Start-Sleep -Milliseconds 350
}while([DateTime]::UtcNow -lt $deadline)
if(!$ready){throw "Native Android gameplay did not complete 120 Vulkan frames: $($logs -join ' ')"}
if((@(Device @('shell','pidof',$Package)) -join '').Trim() -ne $pidLine){
    throw "Native Android player exited or restarted before capture: $Package"
}
$shot=Join-Path $OutDir 'android-native.png'
$start=[Diagnostics.ProcessStartInfo]::new($Adb)
foreach($arg in @('-s',$Serial,'exec-out','screencap','-p')){$start.ArgumentList.Add($arg)}
$start.UseShellExecute=$false;$start.RedirectStandardOutput=$true;$start.RedirectStandardError=$true
$capture=[Diagnostics.Process]::Start($start);$file=[IO.File]::Create($shot)
try{$capture.StandardOutput.BaseStream.CopyTo($file);$file.Flush($true)}finally{$file.Dispose()}
$captureError=$capture.StandardError.ReadToEnd();$capture.WaitForExit()
if($capture.ExitCode -or !(Test-Path -LiteralPath $shot) -or (Get-Item -LiteralPath $shot).Length -lt 128){throw "Native Android screenshot failed: $captureError"}
Add-Type -AssemblyName System.Drawing.Common
$bitmap=[Drawing.Bitmap]::FromFile($shot);$nonBlack=0;$screenSize="$($bitmap.Width)x$($bitmap.Height)"
try{for($y=0;$y -lt $bitmap.Height;$y+=8){for($x=0;$x -lt $bitmap.Width;$x+=8){$pixel=$bitmap.GetPixel($x,$y);if($pixel.R+$pixel.G+$pixel.B -gt 24){$nonBlack++}}}}finally{$bitmap.Dispose()}
if($nonBlack -lt 16){throw "Native Android screenshot is blank ($nonBlack samples)"}
$report=[ordered]@{ok=$true;host='windows';device=$Serial;model=$model;release=$release;package=$Package;component=$component
    nativeRenderer='android-vulkan+wang-embed';apkSha256=(Get-FileHash -LiteralPath $apkItem.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
    nonBlackSamples=$nonBlack;screen=$screenSize;screenshot=$shot;logLines=$logs.Count}
[IO.File]::WriteAllText((Join-Path $OutDir 'report.json'),($report|ConvertTo-Json -Depth 5),[Text.UTF8Encoding]::new($false))
$report|ConvertTo-Json -Compress
