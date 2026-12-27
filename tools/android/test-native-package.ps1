#requires -Version 7.7
# Headless validation of a native Android APK. Never installs or starts a device.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Apk,
    [Parameter(Mandatory)][string]$Package,
    [string]$Root=(Split-Path -Parent (Split-Path -Parent $PSScriptRoot))
)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/build-tooling/vulkan-package.ps1"
$Root=[IO.Path]::GetFullPath($Root)
$toolchain=& "$PSScriptRoot/ensure-toolchain.ps1" -Action status -Root $Root|ConvertFrom-Json -AsHashtable -DateKind String
if(!$toolchain.installed){throw "Managed Android toolchain incomplete: $($toolchain.missing -join ', ')"}
$apkItem=Get-Item -LiteralPath $Apk -Force
if($apkItem.PSIsContainer -or $apkItem.LinkType -or ($apkItem.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
   $apkItem.Length -lt 4096 -or $apkItem.Length -gt 512MB){throw 'Invalid Android APK file'}
$zip=[IO.Compression.ZipFile]::OpenRead($apkItem.FullName)
try{
    Assert-VulkanPackage $zip
    $names=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach($entry in $zip.Entries){
        if(!$names.Add($entry.FullName)){throw "Duplicate APK entry: $($entry.FullName)"}
        if($entry.FullName -match '\.(wasm|html?|m?js)$' -or $entry.FullName -match '^assets/site/') {throw "Web payload in native Android APK: $($entry.FullName)"}
    }
    foreach($name in 'classes.dex','assets/modules/gameplay.wanglib','assets/player.identity.json'){
        if(!$zip.GetEntry($name)){throw "Native APK is missing $name"}
    }
    $dexStream=$zip.GetEntry('classes.dex').Open();$dexMemory=[IO.MemoryStream]::new()
    try{$dexStream.CopyTo($dexMemory)}finally{$dexStream.Dispose()}
    $dex=[Text.Encoding]::ASCII.GetString($dexMemory.ToArray());$dexMemory.Dispose()
    if($dex.Contains('android/webkit/WebView') -or $dex.Contains('org/chromium')){throw 'WebView references remain in the Android DEX'}
    foreach($abi in 'x86_64','arm64-v8a'){
        foreach($leaf in 'libblackengine.so','libwang_embed.so'){
            if(!$zip.GetEntry("lib/$abi/$leaf")){throw "Native APK is missing lib/$abi/$leaf"}
        }
    }
    $wbcEntry=$zip.GetEntry('assets/modules/gameplay.wanglib')
    $wbcStream=$wbcEntry.Open();$magic=[byte[]]::new(8)
    try{$null=$wbcStream.Read($magic,0,8)}finally{$wbcStream.Dispose()}
    if([Text.Encoding]::ASCII.GetString($magic) -cne 'WANGWBC1'){throw 'Android gameplay module is not WANGWBC1'}
    $idReader=[IO.StreamReader]::new($zip.GetEntry('assets/player.identity.json').Open())
    try{$identity=$idReader.ReadToEnd()|ConvertFrom-Json -AsHashtable -DateKind String}finally{$idReader.Dispose()}
    if($identity.applicationId -cne $Package){throw 'APK identity does not match the expected package'}
}finally{$zip.Dispose()}

$aapt=Join-Path $toolchain.sdkRoot 'build-tools/35.0.0/aapt2'
$apksigner=Join-Path $toolchain.sdkRoot 'build-tools/35.0.0/lib/apksigner.jar'
$suffix=if($IsWindows){'.exe'}else{''}
$state=Get-Content -LiteralPath (Join-Path $toolchain.toolchainRoot 'toolchain-state.json') -Raw|ConvertFrom-Json -AsHashtable -DateKind String
if(!$state.jdkHome){throw 'Managed JDK home is missing from the Android toolchain manifest'}
$java=Join-Path $state.jdkHome "bin/java$suffix"
$badging=& $aapt 'dump' 'badging' $apkItem.FullName 2>&1
if($LASTEXITCODE -or !($badging -match "package: name='$([regex]::Escape($Package))'")){throw 'AAPT2 rejected Android package identity'}
if (!($badging -match "uses-feature: name='android.hardware.vulkan.version'") -or
    ($badging -match 'uses-gl-es:|uses-feature: name=.android.hardware.opengles')) { throw 'Expected Vulkan feature in the native Android manifest' }
$signature=& $java '-jar' $apksigner 'verify' '--verbose' $apkItem.FullName 2>&1
if($LASTEXITCODE){throw "APK signature verification failed: $($signature -join ' ')"}

$ndkBin=Join-Path $toolchain.sdkRoot 'ndk/27.2.12479018/toolchains/llvm/prebuilt'
$prebuilt=Get-ChildItem -LiteralPath $ndkBin -Directory|Select-Object -First 1
$readelf=Join-Path $prebuilt.FullName 'bin/llvm-readelf'
$alignments=[Collections.Generic.List[object]]::new()
$zip=[IO.Compression.ZipFile]::OpenRead($apkItem.FullName)
try{
    foreach($abi in 'x86_64','arm64-v8a'){
        foreach($leaf in 'libblackengine.so','libwang_embed.so'){
            $entry=$zip.GetEntry("lib/$abi/$leaf");$file=Join-Path ([IO.Path]::GetTempPath()) ("be-android-elf-"+[guid]::NewGuid().ToString('N')+'.so')
            $stream=$entry.Open();$target=[IO.File]::Create($file)
            try{$stream.CopyTo($target)}finally{$stream.Dispose();$target.Dispose()}
            try{
                if ($leaf -eq 'libblackengine.so') {
                    $deps=& $readelf '-W' '-d' $file 2>&1
                    if ($LASTEXITCODE -or !($deps -match 'NEEDED.*libvulkan\.so') -or ($deps -match 'NEEDED.*lib(GLES|EGL)')) {
                        throw "Expected native Vulkan dependencies for $abi/$leaf"
                    }
                }
                $lines=& $readelf '-W' '-l' $file 2>&1
                if($LASTEXITCODE){throw "llvm-readelf failed for $abi/$leaf"}
                $loads=@($lines|Where-Object {$_ -match '^\s*LOAD\s+'})
                if($loads.Count -lt 3){throw "ELF has no readable LOAD segments: $abi/$leaf"}
                $minimum=[int64]::MaxValue
                foreach($line in $loads){
                    $parts=@(([string]$line).Trim() -split '\s+')
                    $alignment=[Convert]::ToInt64($parts[$parts.Count-1].Substring(2),16)
                    if($alignment -lt 16384){throw "ELF segment is not 16 KB aligned: $abi/$leaf $line"}
                    $minimum=[math]::Min($minimum,$alignment)
                }
                $alignments.Add([ordered]@{abi=$abi;library=$leaf;segments=$loads.Count;minimum=$minimum})
            }finally{if(Test-Path -LiteralPath $file){Remove-Item -LiteralPath $file -Force}}
        }
    }
}finally{$zip.Dispose()}
[ordered]@{ok=$true;format='be.android-native-package/1';package=$Package;apkBytes=$apkItem.Length
    apkSha256=(Get-FileHash -LiteralPath $apkItem.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
    gameplayWbc='WANGWBC1';webview=$false;abis=@('arm64-v8a','x86_64');loadSegments=@($alignments)
    signature='verified';emulator=$false;systemJdk=$false}|ConvertTo-Json -Compress -Depth 6
