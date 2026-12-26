#requires -Version 7.5
# Native-host acceptance for the offline Android WebView player on Windows.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Apk,
    [Parameter(Mandatory)][string]$Package,
    [Parameter(Mandatory)][string]$Adb,
    [string]$Manager='',
    [int]$Instance=0,
    [string]$Serial='',
    [string]$Sdk=$env:ANDROID_HOME,
    [string]$OutDir=''
)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
if(!$OutDir){$OutDir=Join-Path $root "build/android-webview-verify/$([guid]::NewGuid().ToString('N'))"}
[void][IO.Directory]::CreateDirectory($OutDir)
$apkItem=Get-Item -LiteralPath $Apk -Force
if($apkItem.PSIsContainer -or $apkItem.LinkType -or $apkItem.Length -lt 4096 -or $apkItem.Length -gt 512MB){throw 'Invalid Android WebView APK'}
if(!(Test-Path -LiteralPath $Adb -PathType Leaf)){$command=Get-Command $Adb -CommandType Application -ErrorAction SilentlyContinue|Select-Object -First 1;if($command){$Adb=$command.Source}}
if(!(Test-Path -LiteralPath $Adb -PathType Leaf)){throw 'ADB is unavailable for the selected local Android host'}
if(!$Sdk){$Sdk=$env:ANDROID_SDK_ROOT}
if(!$Sdk){$Sdk=Split-Path (Split-Path $Adb -Parent) -Parent}
$aapt=Join-Path (Get-Item -LiteralPath $Sdk -Force).FullName 'build-tools/35.0.0/aapt2.exe'
if(!(Test-Path -LiteralPath $aapt -PathType Leaf)){throw 'Android SDK build-tools 35.0.0 aapt2 is required for WebView verification'}
$badging=& $aapt dump badging $apkItem.FullName 2>&1
if($LASTEXITCODE -or ($badging -match 'android.permission.INTERNET')){throw 'Offline WebView APK must not request INTERNET permission'}

$zip=[IO.Compression.ZipFile]::OpenRead($apkItem.FullName)
try{
    foreach($entry in 'assets/site/index.html','assets/site/player.mjs','assets/site/game.mjs','assets/site/gameplay.wasm','assets/site/updates.json','assets/site/player.identity.json','classes.dex'){
        if(!$zip.GetEntry($entry)){throw "WebView APK is missing $entry"}
    }
    $dexEntry=$zip.GetEntry('classes.dex');$stream=$dexEntry.Open();$memory=[IO.MemoryStream]::new()
    try{$stream.CopyTo($memory);$dex=[Text.Encoding]::ASCII.GetString($memory.ToArray())}finally{$stream.Dispose();$memory.Dispose()}
    if(!$dex.Contains('android/webkit/WebView')){throw 'WebView APK has no Android WebView shell'}
    if($zip.Entries.FullName -match '^lib/'){throw 'Offline WebView APK unexpectedly contains native libraries'}
}finally{$zip.Dispose()}

function Device([string[]]$DeviceArgs){$result=& $script:Adb -s $script:serial @DeviceArgs 2>&1;if($LASTEXITCODE){throw "ADB failed ($($DeviceArgs -join ' ')): $($result -join ' ')"};return $result}
if($Manager){
    if(!(Test-Path -LiteralPath $Manager -PathType Leaf)){throw 'Configured MuMuManager does not exist'}
    $info=& $Manager info -v $Instance | ConvertFrom-Json
    if($LASTEXITCODE -or $info.error_code -ne 0 -or $info.index -ne $Instance){throw 'Configured MuMu instance is unavailable'}
    if(!$info.is_process_started){& $Manager control -v $Instance launch;if($LASTEXITCODE){throw 'MuMu launch failed'}}
    $deadline=[datetime]::UtcNow.AddSeconds(100)
    do{$info=& $Manager info -v $Instance | ConvertFrom-Json;if($LASTEXITCODE -or $info.error_code -ne 0){throw 'MuMu status query failed'};if($info.is_android_started){break};Start-Sleep -Seconds 2}while([datetime]::UtcNow -lt $deadline)
    if(!$info.is_android_started -or $info.adb_host_ip -ne '127.0.0.1' -or !$info.adb_port){throw 'MuMu ADB is not ready'}
    $script:serial="127.0.0.1:$($info.adb_port)"
}elseif(!$Serial){throw 'BlueStacks verification requires serial in .env_local/android.json'}else{$script:serial=$Serial}
$connect=& $Adb connect $script:serial 2>&1
if($LASTEXITCODE -and !$connect){throw 'ADB connect failed'}
if((Device @('shell','getprop','sys.boot_completed')|Out-String).Trim() -ne '1'){throw 'Selected Android host is not booted'}
$sha=(Get-FileHash -LiteralPath $apkItem.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
Device @('install','-r',$apkItem.FullName)|Out-Null
$resolved=@(Device @('shell','cmd','package','resolve-activity','--brief',$Package))
$component=($resolved|Where-Object{$_ -match '/'}|Select-Object -First 1) -replace '\s',''
if(!$component -or !$component.EndsWith('/com.blackengine.player.WebPlayerActivity',[StringComparison]::Ordinal)){throw 'APK did not resolve to WebPlayerActivity'}
Device @('shell','am','force-stop',$Package)|Out-Null
Device @('logcat','-c')|Out-Null
$launch=@(Device @('shell','am','start','-W','-n',$component))
if(!($launch -match 'Status: ok')){throw 'Offline WebView player failed to launch'}
$appPid=(Device @('shell','pidof',$Package)|Out-String).Trim()
if(!$appPid){throw 'Offline WebView player exited on launch'}
$deadline=[datetime]::UtcNow.AddSeconds(20);$logs=@()
do{$logs=@(Device @('logcat','-d',"--pid=$appPid",'-s','BlackEngine:I'));if($logs -match 'BlackEngine frame rendered'){break};Start-Sleep -Milliseconds 500}while([datetime]::UtcNow -lt $deadline)
if(!($logs -match 'BlackEngine frame rendered')){throw "Offline WebView player did not render: $($logs -join ' ')"}
Device @('shell','input','keyevent','4')|Out-Null
$deadline=[datetime]::UtcNow.AddSeconds(5)
do{$logs=@(Device @('logcat','-d',"--pid=$appPid",'-s','BlackEngine:I'));if($logs -match 'Android Back control "paused"'){break};Start-Sleep -Milliseconds 250}while([datetime]::UtcNow -lt $deadline)
if(!($logs -match 'Android Back control "paused"')){throw 'Android Back did not pause the WebView game'}
if(!(Device @('shell','pidof',$Package))){throw 'Paused WebView player exited'}
Device @('shell','input','tap','640','410')|Out-Null
$deadline=[datetime]::UtcNow.AddSeconds(5)
do{$logs=@(Device @('logcat','-d',"--pid=$appPid",'-s','BlackEngine:I'));if($logs -match 'Web BlackEngine pause state: running'){break};Start-Sleep -Milliseconds 250}while([datetime]::UtcNow -lt $deadline)
if(!($logs -match 'Web BlackEngine pause state: running')){throw 'WebView pause overlay did not resume'}
$shot=Join-Path $OutDir 'android-webview.png'
& $Adb -s $script:serial exec-out screencap -p > $shot
if($LASTEXITCODE -or !(Test-Path -LiteralPath $shot) -or (Get-Item -LiteralPath $shot).Length -lt 128){throw 'Android WebView screenshot failed'}
Add-Type -AssemblyName System.Drawing
$image=[Drawing.Bitmap]::FromFile($shot)
try{$lit=0;for($y=0;$y -lt $image.Height;$y+=8){for($x=0;$x -lt $image.Width;$x+=8){$p=$image.GetPixel($x,$y);if($p.R+$p.G+$p.B -gt 24){$lit++}}};if($lit -lt 16){throw 'Android WebView screenshot is blank'}}finally{$image.Dispose()}
[ordered]@{ok=$true;provider=$(if($Manager){'mumu'}else{'bluestacks'});device=$script:serial;package=$Package;apkSha256=$sha;rendered=$true;paused=$true;resumed=$true;nonBlackSamples=$lit;screenshot=$shot}|ConvertTo-Json -Compress
