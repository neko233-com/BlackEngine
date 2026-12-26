#requires -Version 7.7
# Build the sibling Wang Embed Android runtime with BlackEngine-managed modules.
[CmdletBinding()]
param(
    [ValidateSet('plan','status','build')][string]$Action='build',
    [string]$Root=(Split-Path -Parent (Split-Path -Parent $PSScriptRoot)),
    [ValidateSet('auto','windows-x64','macos-arm64','macos-x64','linux-x64')][string]$HostPlatform='auto'
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest

$Root=[IO.Path]::GetFullPath($Root)
$ensure=Join-Path $PSScriptRoot 'ensure-toolchain.ps1'
if(!(Test-Path -LiteralPath $ensure -PathType Leaf)){throw 'Managed Android toolchain installer is missing'}
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'wang.ps1')
$wang=Get-Wang
$wangItem=Get-Item -LiteralPath $wang -Force
if($wangItem -isnot [IO.FileInfo] -or $wangItem.LinkType -or ($wangItem.Attributes -band [IO.FileAttributes]::ReparsePoint)){
    throw 'Get-Wang did not resolve a regular current Wang Release compiler'
}
$wangHash=(Get-FileHash -LiteralPath $wangItem.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
$wangRepo=Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $wangItem.FullName))
if(!(Test-Path -LiteralPath (Join-Path $wangRepo 'crates/wang-embed/Cargo.toml') -PathType Leaf)){
    throw "Resolved Wang compiler has no sibling wang-embed crate: $wangRepo"
}

$target='aarch64-linux-android'
$ndkVersion='27.2.12479018'
$cargoCommand='cargo build --locked --release -p wang-embed --target aarch64-linux-android'
$libraryPath=Join-Path $wangRepo "target/$target/release/libwang_embed.so"
$manifestPath=Join-Path $Root ".env_local/android/toolchain/wang-embed/$target.json"

function Emit([object]$Value){$Value|ConvertTo-Json -Compress -Depth 10}
function Invoke-Toolchain([ValidateSet('plan','status','ensure')][string]$ToolAction,[switch]$ShowOutput){
    if($ShowOutput){& $ensure -Action $ToolAction -Root $Root -HostPlatform $HostPlatform | Out-Host}
    else{
        $raw=& $ensure -Action $ToolAction -Root $Root -HostPlatform $HostPlatform
        if($raw -isnot [string]){throw "Android toolchain $ToolAction returned no JSON status"}
        try{return ($raw|ConvertFrom-Json -AsHashtable -DateKind String)}catch{throw "Invalid Android toolchain $ToolAction response"}
    }
}
function Test-RegularFile([string]$Path){
    if(!(Test-Path -LiteralPath $Path -PathType Leaf)){return $false}
    $item=Get-Item -LiteralPath $Path -Force
    return $item -is [IO.FileInfo] -and !$item.LinkType -and !($item.Attributes -band [IO.FileAttributes]::ReparsePoint)
}
function Get-EmbedState([Collections.IDictionary]$Toolchain){
    $libraryExists=Test-RegularFile $libraryPath
    $libraryHash=if($libraryExists){(Get-FileHash -LiteralPath $libraryPath -Algorithm SHA256).Hash.ToLowerInvariant()}else{''}
    $record=$null
    if(Test-RegularFile $manifestPath){
        try{$record=Get-Content -LiteralPath $manifestPath -Raw|ConvertFrom-Json -AsHashtable -DateKind String}catch{$record=$null}
    }
    $verified=$libraryExists -and $record -and $record.format -ceq 'be.android-embed-build/1' -and
        $record.host -ceq $Toolchain.host -and $record.target -ceq $target -and $record.ndkVersion -ceq $ndkVersion -and
        $record.librarySha256 -ceq $libraryHash -and $record.wangCompilerSha256 -ceq $wangHash
    return [ordered]@{
        ok=$true;action='status';format='be.android-embed/1';host=$Toolchain.host;target=$target;ndkVersion=$ndkVersion
        toolchainInstalled=[bool]$Toolchain.installed;toolchainMissing=@($Toolchain.missing)
        built=[bool]$libraryExists;verified=[bool]$verified;libraryPath=$libraryPath;librarySha256=$libraryHash
        manifestPath=$manifestPath;wangCompilerPath=$wangItem.FullName;wangCompilerSha256=$wangHash
        emulator=$false;systemJdk=$false
    }
}

$reportBase=[ordered]@{
    ok=$true;format='be.android-embed/1';target=$target;ndkVersion=$ndkVersion
    libraryPath=$libraryPath;manifestPath=$manifestPath
    wangCompilerPath=$wangItem.FullName;wangCompilerSha256=$wangHash;cargoCommand=$cargoCommand
    environment=@('ANDROID_NDK_HOME','CC_aarch64_linux_android','AR_aarch64_linux_android',
        'CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER','CARGO_TARGET_AARCH64_LINUX_ANDROID_AR')
    emulator=$false;systemJdk=$false
}

if($Action -ceq 'plan'){
    $toolchain=Invoke-Toolchain 'plan'
    $reportBase.host=$toolchain.host;$reportBase.toolchainRoot=$toolchain.toolchainRoot;$reportBase.sdkRoot=$toolchain.sdkRoot
    $reportBase.action='plan'
    Emit $reportBase
    return
}
if($Action -ceq 'status'){
    $toolchain=Invoke-Toolchain 'status'
    $state=Get-EmbedState $toolchain
    $state.toolchainRoot=$toolchain.toolchainRoot
    $state.sdkRoot=$toolchain.sdkRoot
    Emit $state
    return
}

Invoke-Toolchain 'ensure' -ShowOutput
$toolchain=Invoke-Toolchain 'status'
if(!$toolchain.installed){throw "Managed Android toolchain is incomplete: $(@($toolchain.missing) -join ', ')"}
$ndk=Join-Path $toolchain.sdkRoot "ndk/$ndkVersion"
$prebuiltRoot=Join-Path $ndk 'toolchains/llvm/prebuilt'
if(!(Test-Path -LiteralPath $prebuiltRoot -PathType Container)){throw "Pinned Android NDK is missing: $ndk"}
$prebuilts=@(Get-ChildItem -LiteralPath $prebuiltRoot -Directory -Force|Where-Object {
    !$_.LinkType -and !($_.Attributes -band [IO.FileAttributes]::ReparsePoint)
})
if($prebuilts.Count -ne 1){throw "Expected one local NDK host toolchain under $prebuiltRoot"}
$bin=Join-Path $prebuilts[0].FullName 'bin'
$suffix=if($toolchain.host -ceq 'windows-x64'){'.exe'}else{''}
$clangSuffix=if($toolchain.host -ceq 'windows-x64'){'.cmd'}else{''}
$clang=Join-Path $bin "aarch64-linux-android26-clang$clangSuffix"
$ar=Join-Path $bin "llvm-ar$suffix"
foreach($path in $clang,$ar){if(!(Test-RegularFile $path)){throw "Pinned NDK tool is missing or linked: $path"}}

$cargoCommandInfo=Get-Command cargo -CommandType Application -ErrorAction SilentlyContinue|Select-Object -First 1
if(!$cargoCommandInfo){throw 'Cargo is unavailable; install the Rust build toolchain before building wang-embed'}
$cargo=$cargoCommandInfo.Source
$environment=[ordered]@{
    ANDROID_NDK_HOME=$ndk
    CC_aarch64_linux_android=$clang
    AR_aarch64_linux_android=$ar
    CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER=$clang
    CARGO_TARGET_AARCH64_LINUX_ANDROID_AR=$ar
}
$previous=[ordered]@{}
foreach($name in $environment.Keys){$previous[$name]=[Environment]::GetEnvironmentVariable($name,[EnvironmentVariableTarget]::Process)}
$timer=[Diagnostics.Stopwatch]::StartNew()
try{
    foreach($name in $environment.Keys){[Environment]::SetEnvironmentVariable($name,[string]$environment[$name],[EnvironmentVariableTarget]::Process)}
    Push-Location -LiteralPath $wangRepo
    try{
        Invoke-BeProcess -FilePath $cargo -ArgumentList @('build','--locked','--release','-p','wang-embed','--target',$target) `
            -TimeoutSeconds 3600 -MinFreeMiB 2048
    }finally{Pop-Location}
}finally{
    $timer.Stop()
    foreach($name in $previous.Keys){[Environment]::SetEnvironmentVariable($name,$previous[$name],[EnvironmentVariableTarget]::Process)}
}

if(!(Test-RegularFile $libraryPath)){throw "Cargo completed without a regular Android wang-embed library: $libraryPath"}
$libraryHash=(Get-FileHash -LiteralPath $libraryPath -Algorithm SHA256).Hash.ToLowerInvariant()
$record=[ordered]@{
    format='be.android-embed-build/1';host=$toolchain.host;target=$target;ndkVersion=$ndkVersion
    wangCompilerPath=$wangItem.FullName;wangCompilerSha256=$wangHash
    cargoPath=$cargo;cargoCommand=$cargoCommand;ndkRoot=$ndk;clangPath=$clang;arPath=$ar
    libraryPath=$libraryPath;libraryBytes=(Get-Item -LiteralPath $libraryPath).Length;librarySha256=$libraryHash
    builtAt=[DateTimeOffset]::UtcNow.ToString('O');durationSeconds=[math]::Round($timer.Elapsed.TotalSeconds,3)
}
[void][IO.Directory]::CreateDirectory((Split-Path -Parent $manifestPath))
$temp="$manifestPath.$PID.tmp"
[IO.File]::WriteAllText($temp,($record|ConvertTo-Json -Compress -Depth 10),[Text.UTF8Encoding]::new($false))
Move-Item -LiteralPath $temp -Destination $manifestPath -Force
$reportBase.action='build';$reportBase.ndkRoot=$ndk;$reportBase.clangPath=$clang;$reportBase.arPath=$ar
$reportBase.cargoPath=$cargo;$reportBase.libraryBytes=$record.libraryBytes;$reportBase.librarySha256=$libraryHash
$reportBase.durationSeconds=$record.durationSeconds;$reportBase.manifestPath=$manifestPath
Emit $reportBase
