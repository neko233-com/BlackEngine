#requires -Version 7.5
<##
.SYNOPSIS
Inspect, plan, or install the managed BlackEngine Android native build modules.
.DESCRIPTION
Installs a local Temurin JDK 17, Android command-line tools, API 35, build-tools,
NDK, CMake and bundletool under .env_local/android/toolchain. Never installs the
Android Emulator or system images, and never reads JAVA_HOME or PATH for Java.
#>
[CmdletBinding()]
param(
    [ValidateSet('plan','status','ensure')][string]$Action='status',
    [string]$Root=(Split-Path -Parent (Split-Path -Parent $PSScriptRoot)),
    [string]$SdkRoot='',
    [switch]$RequireCached,
    [ValidateSet('auto','windows-x64','macos-arm64','macos-x64','linux-x64')][string]$HostPlatform='auto'
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest

$Root=[IO.Path]::GetFullPath($Root)
$localRoot=Join-Path $Root '.env_local/android'
$toolchainRoot=Join-Path $localRoot 'toolchain'
if(!$SdkRoot){$SdkRoot=Join-Path $toolchainRoot 'sdk'}
$SdkRoot=[IO.Path]::GetFullPath($SdkRoot)
$manifestPath=Join-Path $PSScriptRoot 'android-toolchain.json'
$manifest=Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json -AsHashtable -DateKind String
if($manifest.format -cne 'be.android-toolchain-spec/1' -or $manifest.usesSystemJdk -ne $false -or
   $manifest.installEmulator -ne $false -or $manifest.installSystemImages -ne $false){
    throw 'Invalid Android toolchain specification'
}
if($manifest.bundletool.version -cnotmatch '\A\d+\.\d+\.\d+\z' -or
   $manifest.bundletool.sha256 -cnotmatch '\A[0-9a-f]{64}\z' -or
   $manifest.bundletool.name -cne "bundletool-all-$($manifest.bundletool.version).jar") {throw 'Invalid pinned bundletool package'}
if($HostPlatform -ceq 'auto'){
    $arch=[Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString().ToLowerInvariant()
    if($IsWindows -and $arch -ceq 'x64'){$HostPlatform='windows-x64'}
    elseif($IsMacOS -and $arch -ceq 'arm64'){$HostPlatform='macos-arm64'}
    elseif($IsMacOS -and $arch -ceq 'x64'){$HostPlatform='macos-x64'}
    elseif($IsLinux -and $arch -ceq 'x64'){$HostPlatform='linux-x64'}
    else{throw "Unsupported Android tooling host: $([Runtime.InteropServices.RuntimeInformation]::OSDescription) / $arch"}
}
$cli=$manifest.commandLineTools.downloads[$HostPlatform]
if(!$cli -or $cli.sha256 -cnotmatch '\A[0-9a-f]{64}\z'){throw "No verified Android command-line tools for $HostPlatform"}
$revision=[string]$manifest.commandLineTools.revision
$sdkPackages=@($manifest.sdkPackages | ForEach-Object {[string]$_})
$jdkHome=''
$statePath=Join-Path $toolchainRoot 'toolchain-state.json'
$progressPath=Join-Path $toolchainRoot 'progress.json'
$androidCli=Join-Path $SdkRoot "cmdline-tools/$revision/bin/$(if($IsWindows){'android.exe'}else{'android'})"
$bundletoolPath=''

function Emit([object]$Value){$Value|ConvertTo-Json -Compress -Depth 8}
function Get-ExpectedPlatformTools {
    $name=if($IsWindows){'adb.exe'}else{'adb'}
    return Join-Path (Join-Path $SdkRoot 'platform-tools') $name
}
function Get-CurrentState {
    if(!(Test-Path -LiteralPath $statePath -PathType Leaf)){return $null}
    try{$value=Get-Content -LiteralPath $statePath -Raw|ConvertFrom-Json -AsHashtable -DateKind String}catch{return $null}
    if($value.format -cne 'be.android-toolchain-state/1' -or $value.host -cne $HostPlatform){return $null}
    return $value
}
function Test-Leaf([string]$Path){
    if(!(Test-Path -LiteralPath $Path -PathType Leaf)){return $false}
    $item=Get-Item -LiteralPath $Path -Force
    return !$item.LinkType -and !($item.Attributes -band [IO.FileAttributes]::ReparsePoint)
}
function Get-Missing([Collections.IDictionary]$State){
    $missing=[Collections.Generic.List[string]]::new()
    $script:bundletoolPath=''
    if($State -and $State.jdkHome){$script:jdkHome=[string]$State.jdkHome}
    if(!$script:jdkHome){
        $runtimeRoot=Join-Path $toolchainRoot 'runtime'
        $javaName=if($IsWindows){'java.exe'}else{'java'}
        $compilerName=if($IsWindows){'javac.exe'}else{'javac'}
        $runtime=Get-ChildItem -LiteralPath $runtimeRoot -Directory -Filter 'jdk17-*' -ErrorAction SilentlyContinue|
            Sort-Object LastWriteTimeUtc -Descending|Where-Object {
                (Test-Leaf (Join-Path $_.FullName "bin/$javaName")) -and (Test-Leaf (Join-Path $_.FullName "bin/$compilerName"))
            }|Select-Object -First 1
        if($runtime){$script:jdkHome=$runtime.FullName}
    }
    if(!$script:jdkHome -or !(Test-Leaf (Join-Path $script:jdkHome $(if($IsWindows){'bin/java.exe'}else{'bin/java'}))) -or
       !(Test-Leaf (Join-Path $script:jdkHome $(if($IsWindows){'bin/javac.exe'}else{'bin/javac'})))){$missing.Add('Temurin JDK 17')}
    if(!(Test-Leaf $script:androidCli)){$missing.Add("Android CLI $revision")}
    if(!(Test-Leaf (Get-ExpectedPlatformTools))){$missing.Add('platform-tools')}
    if(!(Test-Leaf (Join-Path $SdkRoot 'platforms/android-35/android.jar'))){$missing.Add('platforms;android-35')}
    $suffix=if($IsWindows){'.exe'}else{''}
    foreach($tool in "aapt2$suffix","zipalign$suffix","apksigner$suffix"){
        if(!(Test-Leaf (Join-Path $SdkRoot "build-tools/35.0.0/$tool"))){$missing.Add('build-tools;35.0.0');break}
    }
    $ndkBin=Join-Path $SdkRoot 'ndk/27.2.12479018/toolchains/llvm/prebuilt'
    if(Test-Path $ndkBin){
        $prebuilt=Get-ChildItem -LiteralPath $ndkBin -Directory -ErrorAction SilentlyContinue|Select-Object -First 1
        $clang=if($IsWindows){'aarch64-linux-android26-clang.cmd'}else{'aarch64-linux-android26-clang'}
        if(!$prebuilt -or !(Test-Leaf (Join-Path $prebuilt.FullName "bin/$clang"))){$missing.Add('ndk;27.2.12479018')}
    }else{$missing.Add('ndk;27.2.12479018')}
    $cmake=Join-Path $SdkRoot 'cmake/3.22.1/bin/cmake'
    if($IsWindows){$cmake+='.exe'}
    if(!(Test-Leaf $cmake)){$missing.Add('cmake;3.22.1')}
    if($State -and $State.bundletoolPath){$script:bundletoolPath=[string]$State.bundletoolPath}
    if(!$script:bundletoolPath -or !(Test-Leaf $script:bundletoolPath)){$missing.Add('bundletool')}
    return @($missing)
}
function Write-ProgressState([string]$Status,[string]$Stage,[int]$Percent,[string]$Message){
    $record=[ordered]@{format='be.android-toolchain-progress/1';status=$Status;host=$HostPlatform;stage=$Stage
        percent=[math]::Min(100,[math]::Max(0,$Percent));message=$Message;updatedAt=[DateTimeOffset]::UtcNow.ToString('O')}
    [void][IO.Directory]::CreateDirectory($toolchainRoot)
    $temp="$progressPath.$PID.tmp"
    [IO.File]::WriteAllText($temp,($record|ConvertTo-Json -Compress),[Text.UTF8Encoding]::new($false))
    Move-Item -LiteralPath $temp -Destination $progressPath -Force
    Write-Progress -Id 1 -Activity 'BlackEngine Android modules' -Status $Message -PercentComplete $record.percent
    [Console]::Out.WriteLine('[BE_ANDROID_TOOLCHAIN] '+($record|ConvertTo-Json -Compress))
}
function Download-Verified([string]$Url,[string]$Name,[string]$Sha256,[string]$Stage,[int]$Begin,[int]$Span){
    $downloads=Join-Path $toolchainRoot 'downloads'
    [void][IO.Directory]::CreateDirectory($downloads)
    $destination=Join-Path $downloads ("$($Sha256.Substring(0,16))-$Name")
    if(Test-Leaf $destination){
        $actual=(Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash.ToLowerInvariant()
        if($actual -ceq $Sha256){return $destination}
        throw "Cached Android toolchain archive has a checksum mismatch: $destination"
    }
    if(Test-Path -LiteralPath $destination){throw "Refusing a non-file Android toolchain cache entry: $destination"}
    $partial="$destination.$([guid]::NewGuid().ToString('N')).part"
    $client=[Net.Http.HttpClient]::new()
    $response=$null;$inputStream=$null;$outputStream=$null
    try{
        $response=$client.GetAsync($Url,[Net.Http.HttpCompletionOption]::ResponseHeadersRead).GetAwaiter().GetResult()
        $response.EnsureSuccessStatusCode()|Out-Null
        $total=$response.Content.Headers.ContentLength
        $inputStream=$response.Content.ReadAsStream()
        $outputStream=[IO.File]::Open($partial,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        $buffer=[byte[]]::new(1048576);$received=0L;$last=-1
        while(($read=$inputStream.Read($buffer,0,$buffer.Length)) -gt 0){
            $outputStream.Write($buffer,0,$read);$received+=$read
            if($total -gt 0){$percent=[int][math]::Floor($received*100.0/$total);if($percent -ge $last+5 -or $percent -eq 100){
                $last=$percent;Write-ProgressState 'running' $Stage ($Begin+[int]($Span*$percent/100)) "$Name $percent%"
            }}
        }
        $outputStream.Flush($true)
    }finally{
        if($outputStream){$outputStream.Dispose()};if($inputStream){$inputStream.Dispose()};if($response){$response.Dispose()};$client.Dispose()
    }
    $actual=(Get-FileHash -LiteralPath $partial -Algorithm SHA256).Hash.ToLowerInvariant()
    if($actual -cne $Sha256){Remove-Item -LiteralPath $partial -Force;throw "Downloaded Android toolchain archive failed SHA-256: $Name"}
    [IO.File]::Move($partial,$destination)
    return $destination
}
function Get-JdkPackage {
    $parts=switch($HostPlatform){
        'windows-x64' {@('windows','x64','zip')}
        'macos-arm64' {@('mac','aarch64','tar.gz')}
        'macos-x64' {@('mac','x64','tar.gz')}
        'linux-x64' {@('linux','x64','tar.gz')}
    }
    $uri="$($manifest.jdk.api)?architecture=$($parts[1])&heap_size=normal&image_type=jdk&jvm_impl=hotspot&os=$($parts[0])&release_type=ga&vendor=eclipse"
    $assets=@(Invoke-RestMethod -Uri $uri -TimeoutSec 60)
    $asset=$assets|Where-Object {$_.binary.package.name.EndsWith(".$($parts[2])",[StringComparison]::OrdinalIgnoreCase)}|Select-Object -First 1
    if(!$asset -or !$asset.binary.package.checksum -or !$asset.binary.package.link){throw "Temurin JDK 17 archive metadata is incomplete for $HostPlatform"}
    return [ordered]@{name=[string]$asset.binary.package.name;url=[string]$asset.binary.package.link
        sha256=[string]$asset.binary.package.checksum;version=[string]$asset.release_name}
}
function Install-Jdk([Collections.IDictionary]$Package){
    $jdkInstallDir=Join-Path $toolchainRoot "runtime/jdk17-$($Package.sha256.Substring(0,12))"
    $java=Join-Path $jdkInstallDir $(if($IsWindows){'bin/java.exe'}else{'bin/java'})
    if(Test-Leaf $java -and (Test-Leaf (Join-Path $jdkInstallDir $(if($IsWindows){'bin/javac.exe'}else{'bin/javac'})))){return $jdkInstallDir}
    $archive=Download-Verified $Package.url $Package.name $Package.sha256 'jdk-download' 5 20
    $stage=Join-Path $toolchainRoot ("runtime/.jdk-stage-"+[guid]::NewGuid().ToString('N'))
    [void][IO.Directory]::CreateDirectory($stage)
    try{
        if($Package.name.EndsWith('.zip',[StringComparison]::OrdinalIgnoreCase)){Expand-Archive -LiteralPath $archive -DestinationPath $stage -Force}
        else{& tar -xzf $archive -C $stage;if($LASTEXITCODE){throw 'Temurin JDK extraction failed'}}
        $javaName=if($IsWindows){'java.exe'}else{'java'}
        $candidate=Get-ChildItem -LiteralPath $stage -Filter $javaName -File -Recurse|Where-Object {
            Test-Path -LiteralPath (Join-Path $_.Directory.FullName $(if($IsWindows){'javac.exe'}else{'javac'}))
        }|Select-Object -First 1
        if(!$candidate){throw 'Downloaded Temurin archive has no JDK bin/java and bin/javac'}
        $sourceHome=$candidate.Directory.Parent.FullName
        [void][IO.Directory]::CreateDirectory((Split-Path -Parent $jdkInstallDir))
        if(!(Test-Path -LiteralPath $jdkInstallDir)){Move-Item -LiteralPath $sourceHome -Destination $jdkInstallDir}
    }finally{if(Test-Path -LiteralPath $stage){Remove-Item -LiteralPath $stage -Recurse -Force}}
    if(!(Test-Leaf $java)){throw 'Temurin JDK 17 install did not publish bin/java'}
    return $jdkInstallDir
}
function Get-BundletoolPackage {
    return [ordered]@{name=[string]$manifest.bundletool.name;url=[string]$manifest.bundletool.url
        sha256=[string]$manifest.bundletool.sha256;version=[string]$manifest.bundletool.version}
}
function Test-CachedToolchain([Collections.IDictionary]$State,[string[]]$Missing){
    if (!$State -or $Missing.Count -or $State.commandLineToolsRevision -cne $revision -or
        $State.jdkVendor -cne $manifest.jdk.vendor -or $State.jdkVersion -cnotmatch '^jdk-17[.+-]' -or
        $State.jdkSha256 -cnotmatch '^[a-f0-9]{64}$' -or ($State.sdkPackages -join ';') -cne ($sdkPackages -join ';')) {
        return $false
    }
    $runtimeRoot=[IO.Path]::GetFullPath((Join-Path $toolchainRoot 'runtime'))
    $jdkFolder=Get-Item -LiteralPath $jdkHome -Force -ErrorAction SilentlyContinue
    if (!$jdkFolder -or !$jdkFolder.PSIsContainer -or $jdkFolder.LinkType -or
        $jdkFolder.Parent.FullName -cne $runtimeRoot) { return $false }
    $bundle=Get-BundletoolPackage
    $expectedBundle=Join-Path $toolchainRoot "tools/bundletool/$($bundle.name)"
    if ($bundletoolPath -cne $expectedBundle -or $State.bundletoolVersion -cne $bundle.version) { return $false }
    if ((Get-FileHash -LiteralPath $bundletoolPath -Algorithm SHA256).Hash.ToLowerInvariant() -cne $bundle.sha256) {
        throw 'Managed bundletool has a checksum mismatch'
    }
    return $true
}

function Emit-Ready([string]$Cache){
    Write-ProgressState 'complete' 'ready' 100 'Android native build modules are installed and verified'
    Write-Progress -Id 1 -Activity 'BlackEngine Android modules' -Completed
    Emit ([ordered]@{ok=$true;action='ensure';format='be.android-toolchain/1';host=$HostPlatform;installed=$true
        sdkRoot=$SdkRoot;jdkHome=$jdkHome;bundletoolPath=$bundletoolPath;sdkPackages=$sdkPackages;emulator=$false;systemImages=$false
        progressPath=$progressPath;statePath=$statePath;cache=$Cache})
}

function Get-Plan {
    return [ordered]@{ok=$true;action=$Action;format='be.android-toolchain/1';host=$HostPlatform
        toolchainRoot=$toolchainRoot;sdkRoot=$SdkRoot;jdk=[ordered]@{vendor=$manifest.jdk.vendor;major=$manifest.jdk.major;managed=$true;systemFallback=$false}
        sdkPackages=$sdkPackages;commandLineToolsRevision=$revision;bundletool=[string]$manifest.bundletool.version
        emulator=$false;systemImages=$false;networkRequired=($Action -ceq 'ensure')}
}

if($Action -ceq 'plan'){Emit (Get-Plan);return}
$state=Get-CurrentState
$missing=@(Get-Missing $state)
if($Action -ceq 'status'){
    if (!$missing.Count -and !(Test-CachedToolchain $state $missing)) {$missing=@('Android toolchain receipt')}
    $progressRecord=$null
    if(Test-Leaf $progressPath){try{$progressRecord=Get-Content -LiteralPath $progressPath -Raw|ConvertFrom-Json -AsHashtable -DateKind String}catch{}}
    Emit ([ordered]@{ok=$true;action='status';format='be.android-toolchain/1';host=$HostPlatform;toolchainRoot=$toolchainRoot
        sdkRoot=$SdkRoot;installed=($missing.Count -eq 0);missing=$missing;progress=$progressRecord;progressPath=$progressPath;emulator=$false;systemImages=$false})
    return
}

try{
    [void][IO.Directory]::CreateDirectory($toolchainRoot)
    [void][IO.Directory]::CreateDirectory($SdkRoot)
    if (Test-CachedToolchain $state $missing) { Emit-Ready 'hit'; return }
    if ($RequireCached) {throw 'Run be platform install android --accept-licenses to prepare Android support'}
    if ($env:BLACKENGINE_OFFLINE -eq '1') {throw 'Android toolchain unavailable offline'}
    Write-ProgressState 'running' 'resolve-host' 1 'Preparing local Android toolchain; Android Emulator is excluded'
    $jdkPackage=Get-JdkPackage
    $sameJdk=$state -and $state.jdkSha256 -ceq $jdkPackage.sha256 -and $state.jdkHome -and (Test-Leaf (Join-Path $state.jdkHome $(if($IsWindows){'bin/java.exe'}else{'bin/java'})))
    if($sameJdk){$jdkHome=[string]$state.jdkHome}else{$jdkHome=Install-Jdk $jdkPackage}
    Write-ProgressState 'running' 'jdk-ready' 28 "Temurin JDK $($jdkPackage.version) ready"

    $cliRoot=Join-Path $SdkRoot "cmdline-tools/$revision"
    if(!(Test-Leaf $androidCli)){
        $archive=Download-Verified $cli.url $cli.name $cli.sha256 'android-cli-download' 30 16
        $stage=Join-Path $toolchainRoot ("staging/android-cli-"+[guid]::NewGuid().ToString('N'))
        [void][IO.Directory]::CreateDirectory($stage)
        try{
            Expand-Archive -LiteralPath $archive -DestinationPath $stage -Force
            $source=Join-Path $stage 'cmdline-tools'
            if(!(Test-Leaf (Join-Path $source $(if($IsWindows){'bin/android.exe'}else{'bin/android'})))){throw 'Android command-line archive is missing the Android CLI'}
            [void][IO.Directory]::CreateDirectory((Split-Path -Parent $cliRoot))
            if(!(Test-Path -LiteralPath $cliRoot)){Move-Item -LiteralPath $source -Destination $cliRoot}
        }finally{if(Test-Path -LiteralPath $stage){Remove-Item -LiteralPath $stage -Recurse -Force}}
    }
    if(!(Test-Leaf $androidCli)){throw 'Android CLI was not installed'}
    $env:JAVA_HOME=$jdkHome
    $env:PATH=(Join-Path $jdkHome 'bin')+[IO.Path]::PathSeparator+$env:PATH
    $env:ANDROID_HOME=$SdkRoot;$env:ANDROID_SDK_ROOT=$SdkRoot
    $env:ANDROID_USER_HOME=Join-Path $toolchainRoot 'user'
    [void][IO.Directory]::CreateDirectory($env:ANDROID_USER_HOME)
    Write-ProgressState 'running' 'sdk-modules' 49 'Installing Android API 35, NDK, CMake and platform tools; no Emulator package'
    $answers=1..80|ForEach-Object {'y'}
    $answers|& $androidCli '--no-metrics' "--sdk=$SdkRoot" 'sdk' 'install' @sdkPackages 2>&1|ForEach-Object {
        $line=[string]$_
        if($line -match '(?i)(\d{1,3})%'){
            $fraction=[math]::Min(100,[int]$Matches[1])
            Write-ProgressState 'running' 'sdk-modules' (49+[int](36*$fraction/100)) $line
        }elseif($line){[Console]::Out.WriteLine('[BE_ANDROID_SDK] '+$line)}
    }
    if($LASTEXITCODE){throw "Android CLI SDK module installation failed ($LASTEXITCODE)"}
    Write-ProgressState 'running' 'bundletool' 88 'Resolving and verifying the official bundletool release'
    $bundle=Get-BundletoolPackage
    $bundleRoot=Join-Path $toolchainRoot 'tools/bundletool'
    [void][IO.Directory]::CreateDirectory($bundleRoot)
    $bundletoolPath=Join-Path $bundleRoot $bundle.name
    if(!(Test-Leaf $bundletoolPath)){
        $archive=Download-Verified $bundle.url $bundle.name $bundle.sha256 'bundletool-download' 90 5
        if(!(Test-Path -LiteralPath $bundletoolPath)){Copy-Item -LiteralPath $archive -Destination $bundletoolPath}
    }
    $newState=[ordered]@{format='be.android-toolchain-state/1';host=$HostPlatform;createdAt=[DateTimeOffset]::UtcNow.ToString('O')
        jdkVendor=$manifest.jdk.vendor;jdkVersion=$jdkPackage.version;jdkSha256=$jdkPackage.sha256;jdkHome=$jdkHome
        commandLineToolsRevision=$revision;sdkPackages=$sdkPackages;bundletoolVersion=$bundle.version;bundletoolSha256=$bundle.sha256;bundletoolPath=$bundletoolPath}
    $tmp="$statePath.$PID.tmp";[IO.File]::WriteAllText($tmp,($newState|ConvertTo-Json -Compress -Depth 8),[Text.UTF8Encoding]::new($false));Move-Item $tmp $statePath -Force
    $missing=@(Get-Missing $newState)
    if($missing.Count){throw "Android toolchain verification failed: $($missing -join ', ')"}
    if (!(Test-CachedToolchain $newState $missing)) { throw 'Installed Android modules do not match the local toolchain' }
    Emit-Ready 'installed'
}catch{
    try{Write-ProgressState 'failed' 'error' 0 $_.Exception.Message;Write-Progress -Id 1 -Activity 'BlackEngine Android modules' -Completed}catch{}
    throw
}
