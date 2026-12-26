#requires -Version 7.5
# Package the exact offline output of tools/pack-web.ps1 in a small Android WebView shell.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$WebDirectory,
    [Parameter(Mandatory)][string]$OutDir,
    [ValidatePattern('\A[a-zA-Z][a-zA-Z0-9_]*(\.[a-zA-Z][a-zA-Z0-9_]*)+\z')][Parameter(Mandatory)][string]$Package,
    [Parameter(Mandatory)][string]$Label,
    [ValidateRange(1,2100000000)][int]$VersionCode=1,
    [ValidatePattern('\A[0-9]+\.[0-9]+\.[0-9]+\z')][string]$VersionName='1.0.0',
    [ValidateSet('', 'player-position')][string]$Hud='',
    [ValidateRange(240,8192)][int]$Width=1920,
    [ValidateRange(240,8192)][int]$Height=1080,
    [string]$Sdk=$env:ANDROID_HOME
)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$web=Get-Item -LiteralPath $WebDirectory -Force
if (!$web.PSIsContainer -or $web.LinkType -or $web.Attributes -band [IO.FileAttributes]::ReparsePoint) {
    throw 'WebDirectory must be a regular local package directory'
}
foreach ($name in 'index.html','player.mjs','game.mjs','gameplay.wasm','updates.json') {
    if (![IO.File]::Exists((Join-Path $web.FullName $name))) { throw "Missing $name in Web player package" }
}
if (Test-Path -LiteralPath "$WebDirectory/be-media.json") {
    $media=Get-Content -Raw -LiteralPath "$WebDirectory/be-media.json" | ConvertFrom-Json -AsHashtable
    if ($media.Contains('video') -and $media.video.source -cne 'be-video.mp4') {
        throw 'The offline Android host requires an embedded MP4.'
    }
}
$files=@(Get-ChildItem -LiteralPath $web.FullName -Recurse -File -Force)
if (!$files.Count -or $files.Count -gt 4096) { throw 'Web player file count out of range' }
$total=0L
foreach ($file in $files) {
    if ($file.LinkType -or $file.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Linked Web player file: $($file.FullName)" }
    $total += $file.Length
    $relative=[IO.Path]::GetRelativePath($web.FullName,$file.FullName).Replace('\','/')
    if ($relative.StartsWith('../',[StringComparison]::Ordinal) -or $relative.Contains('/../') -or $relative.Contains(':')) {
        throw "Invalid Web player path: $relative"
    }
}
if ($total -gt 512MB) { throw 'Web player package exceeds 512 MiB' }
if (!$Sdk) { $Sdk=$env:ANDROID_SDK_ROOT }
if (!$Sdk) { throw 'Set ANDROID_HOME or ANDROID_SDK_ROOT to an Android SDK installation' }
$Sdk=(Get-Item -LiteralPath $Sdk -Force).FullName
$buildTools=Join-Path $Sdk 'build-tools/35.0.0'
$androidJar=Join-Path $Sdk 'platforms/android-35/android.jar'
$exeSuffix=if ($IsWindows) { '.exe' } else { '' }
$scriptSuffix=if ($IsWindows) { '.bat' } else { '' }
$aapt2=Join-Path $buildTools ('aapt2'+$exeSuffix)
$d8=Join-Path $buildTools ('d8'+$scriptSuffix)
$zipalign=Join-Path $buildTools ('zipalign'+$exeSuffix)
$apksigner=Join-Path $buildTools ('apksigner'+$scriptSuffix)
foreach ($path in $androidJar,$aapt2,$d8,$zipalign,$apksigner) {
    if (![IO.File]::Exists($path)) { throw "Missing Android build tool: $path" }
}
$javaHome=$env:JAVA_HOME
$javac=if ($javaHome) { Join-Path $javaHome ('bin/javac'+$exeSuffix) } else { (Get-Command javac -ErrorAction Stop).Source }
$jar=if ($javaHome) { Join-Path $javaHome ('bin/jar'+$exeSuffix) } else { (Get-Command jar -ErrorAction Stop).Source }
$keytool=if ($javaHome) { Join-Path $javaHome ('bin/keytool'+$exeSuffix) } else { (Get-Command keytool -ErrorAction Stop).Source }
foreach ($tool in $javac,$jar,$keytool) { if (![IO.File]::Exists($tool)) { throw "Missing JDK tool: $tool" } }
if ([string]::IsNullOrWhiteSpace($Label) -or $Label.Length -gt 80 -or $Label -match '[\p{Cc}\p{Zl}\p{Zp}]') {
    throw 'Invalid Android label'
}
[void][Xml.XmlConvert]::VerifyXmlChars($Label)
[void][IO.Directory]::CreateDirectory($OutDir)
$work=Join-Path ([IO.Path]::GetTempPath()) ('be-android-webview-'+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
try {
    $assets=Join-Path $work 'assets'
    $site=Join-Path $assets 'site'
    $classes=Join-Path $work 'classes'
    $dexDir=Join-Path $work 'dex'
    foreach ($directory in $assets,$site,$classes,$dexDir) { [void][IO.Directory]::CreateDirectory($directory) }
    Copy-Item -Path (Join-Path $web.FullName '*') -Destination $site -Recurse -Force
    $labelXml=[Security.SecurityElement]::Escape($Label)
    $orientation=if ($Width -ge $Height) { 'landscape' } else { 'portrait' }
    $manifest=@"
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="$Package" android:versionCode="$VersionCode" android:versionName="$VersionName">
  <uses-sdk android:minSdkVersion="26" android:targetSdkVersion="35" />
  <application android:allowBackup="false" android:hardwareAccelerated="true" android:label="$labelXml" android:theme="@android:style/Theme.Material.NoActionBar" android:usesCleartextTraffic="false" android:enableOnBackInvokedCallback="false">
    <activity android:name="com.blackengine.player.WebPlayerActivity" android:configChanges="keyboardHidden|orientation|screenLayout|screenSize|uiMode" android:exported="true" android:screenOrientation="$orientation" android:windowSoftInputMode="adjustResize">
      <intent-filter><action android:name="android.intent.action.MAIN" /><category android:name="android.intent.category.LAUNCHER" /></intent-filter>
    </activity>
  </application>
</manifest>
"@
    $manifestPath=Join-Path $work 'AndroidManifest.xml'
    [IO.File]::WriteAllText($manifestPath,$manifest,[Text.UTF8Encoding]::new($false))
    $config='package com.blackengine.player; final class WebPlayerConfig { static final boolean PLAYER_POSITION_HUD='+
        ($Hud -ceq 'player-position').ToString().ToLowerInvariant()+'; }'
    $configPath=Join-Path $work 'WebPlayerConfig.java'
    [IO.File]::WriteAllText($configPath,$config,[Text.UTF8Encoding]::new($false))
    $raw=Join-Path $work 'raw.apk'
    $link=@('link','-I',$androidJar,'--manifest',$manifestPath,'-o',$raw,'-A',$assets)
    $toolOutput=& $aapt2 @link 2>&1
    if ($LASTEXITCODE) { throw "AAPT2 link failed: $($toolOutput -join ' ')" }
    $javaOutput=& $javac '-encoding' 'UTF-8' '-source' '17' '-target' '17' '-classpath' $androidJar '-d' $classes `
        $configPath (Join-Path $PSScriptRoot 'WebPlayerActivity.java') 2>&1
    if ($LASTEXITCODE) { throw "Android WebView Java compile failed: $($javaOutput -join ' ')" }
    $hostJar=Join-Path $work 'host.jar'
    $jarOutput=& $jar 'cf' $hostJar '-C' $classes '.' 2>&1
    if ($LASTEXITCODE) { throw "Host jar creation failed: $($jarOutput -join ' ')" }
    $d8Output=& $d8 '--lib' $androidJar '--min-api' '26' '--output' $dexDir $hostJar 2>&1
    if ($LASTEXITCODE -or ![IO.File]::Exists((Join-Path $dexDir 'classes.dex'))) {
        throw "D8 dex conversion failed: $($d8Output -join ' ')"
    }
    Add-Type -AssemblyName System.IO.Compression
    $archive=[IO.Compression.ZipFile]::Open($raw,[IO.Compression.ZipArchiveMode]::Update)
    try {
        $entry=$archive.CreateEntry('classes.dex',[IO.Compression.CompressionLevel]::NoCompression)
        $stream=$entry.Open()
        $dexFile=[IO.File]::OpenRead((Join-Path $dexDir 'classes.dex'))
        try { $dexFile.CopyTo($stream) }
        finally { $dexFile.Dispose(); $stream.Dispose() }
    } finally { $archive.Dispose() }
    $aligned=Join-Path $work 'aligned.apk'
    $alignOutput=& $zipalign '-f' '4' $raw $aligned 2>&1
    if ($LASTEXITCODE) { throw "zipalign failed: $($alignOutput -join ' ')" }
    $localData=[Environment]::GetFolderPath('LocalApplicationData')
    if (!$localData) { throw 'Local application data directory unavailable for the Android debug key' }
    $keyDir=Join-Path $localData 'BlackEngine/Player'
    [void][IO.Directory]::CreateDirectory($keyDir)
    $keyFolder=Get-Item -LiteralPath $keyDir -Force
    if ($keyFolder.LinkType -or $keyFolder.Attributes -band [IO.FileAttributes]::ReparsePoint) {
        throw 'Refusing a linked Android debug-key directory'
    }
    $debugKey=Join-Path $keyDir 'webview-debug.keystore'
    if ([IO.File]::Exists($debugKey)) {
        $keyFile=Get-Item -LiteralPath $debugKey -Force
        if ($keyFile.LinkType -or $keyFile.Attributes -band [IO.FileAttributes]::ReparsePoint) {
            throw 'Refusing a linked Android debug key'
        }
    } else {
        $keyOutput=& $keytool '-genkeypair' '-keystore' $debugKey '-storepass' 'android' '-keypass' 'android' `
            '-alias' 'blackengine-local' '-keyalg' 'RSA' '-keysize' '2048' '-validity' '3650' `
            '-dname' 'CN=BlackEngine Local Debug' '-noprompt' 2>&1
        if ($LASTEXITCODE) { throw "Local debug key creation failed: $($keyOutput -join ' ')" }
    }
    $apk=Join-Path $OutDir 'blackengine-game.apk'
    $signOutput=& $apksigner 'sign' '--ks' $debugKey '--ks-key-alias' 'blackengine-local' '--ks-pass' 'pass:android' `
        '--key-pass' 'pass:android' '--out' $apk $aligned 2>&1
    if ($LASTEXITCODE) { throw "APK signing failed: $($signOutput -join ' ')" }
    $verifyOutput=& $apksigner 'verify' '--verbose' $apk 2>&1
    if ($LASTEXITCODE) { throw "APK signature verification failed: $($verifyOutput -join ' ')" }
    $badging=& $aapt2 'dump' 'badging' $apk 2>&1
    if ($LASTEXITCODE -or !($badging -match "package: name='$([regex]::Escape($Package))' versionCode='$VersionCode' versionName='$([regex]::Escape($VersionName))'")) {
        throw 'Packaged APK identity did not match the project'
    }
    $zip=[IO.Compression.ZipFile]::OpenRead($apk)
    try {
        foreach ($name in 'assets/site/index.html','assets/site/player.mjs','assets/site/game.mjs','assets/site/gameplay.wasm','classes.dex') {
            if (!$zip.GetEntry($name)) { throw "Missing APK entry: $name" }
        }
    } finally { $zip.Dispose() }
    [ordered]@{ok=$true;runtime='BlackEngine WebGPU/WebGL2 WebView';package=$Package;version=$VersionName;build=$VersionCode;
        hud=($Hud -ceq 'player-position');apk=$apk;webFiles=$files.Count;apkBytes=(Get-Item -LiteralPath $apk).Length} | ConvertTo-Json -Compress
} finally {
    if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force }
}
