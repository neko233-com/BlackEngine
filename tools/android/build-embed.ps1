#requires -Version 7.7
# Build the sibling Wang Embed Android runtime with BlackEngine-managed modules.
[CmdletBinding()]
param(
    [ValidateSet('plan','status','build')][string]$Action='build',
    [string]$Root=(Split-Path -Parent (Split-Path -Parent $PSScriptRoot)),
    [ValidateSet('auto','windows-x64','macos-arm64','linux-x64')][string]$HostPlatform='auto',
    [switch]$Force,
    [switch]$PublisherArchives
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
$wangRepo=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../../wang'))
if(!(Test-Path -LiteralPath (Join-Path $wangRepo 'crates/wang-embed/Cargo.toml') -PathType Leaf)){
    throw "Resolved Wang compiler has no sibling wang-embed crate: $wangRepo"
}
$git=Get-Command git -CommandType Application -ErrorAction SilentlyContinue|Select-Object -First 1
if(!$git){throw 'Git is required to pin the sibling Wang Embed source commit'}
$pin=Get-BeEmbedSource $wangRepo $wang
$releaseVersion=$pin.Version
$releaseTag=$pin.Label
$releaseCommit=$pin.Commit
$publisherSupported=$false
if($PublisherArchives){
    $crate=(& $git.Source -C $wangRepo show "${releaseCommit}:crates/wang-embed/Cargo.toml" 2>&1 | Out-String)
    $publisherSupported=$LASTEXITCODE -eq 0 -and $crate -match '(?m)^publisher-archives\s*='
    if(!$publisherSupported -and $Action -ceq 'build'){
        throw "[blocked] Approved Android Embed $releaseTag does not expose protected signed WBC activation"
    }
}
$wangSourceCommit=(& $git.Source -C $wangRepo rev-parse HEAD 2>&1 | Out-String).Trim()
if($LASTEXITCODE -or $wangSourceCommit -cnotmatch '\A[0-9a-f]{40}\z'){throw 'Could not read current sibling Wang source commit'}
$wangSourceStatus=(& $git.Source -C $wangRepo status --porcelain --untracked-files=all 2>&1 | Out-String).Trim()
if($LASTEXITCODE){throw 'Could not inspect sibling Wang source status'}
$wangSourceDirty=[bool]$wangSourceStatus

$targetSpecs=@(
    [ordered]@{target='aarch64-linux-android';abi='arm64-v8a';clangBase='aarch64-linux-android26-clang'
        ccVariable='CC_aarch64_linux_android';arVariable='AR_aarch64_linux_android'
        linkerVariable='CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER';cargoArVariable='CARGO_TARGET_AARCH64_LINUX_ANDROID_AR'},
    [ordered]@{target='x86_64-linux-android';abi='x86_64';clangBase='x86_64-linux-android26-clang'
        ccVariable='CC_x86_64_linux_android';arVariable='AR_x86_64_linux_android'
        linkerVariable='CARGO_TARGET_X86_64_LINUX_ANDROID_LINKER';cargoArVariable='CARGO_TARGET_X86_64_LINUX_ANDROID_AR'}
)
$flavor=if($PublisherArchives){'-publisher'}else{''}
$embedTargetDir=Join-Path $wangRepo "target/be-embed-release-$releaseVersion$flavor"
$publisherHeader=Join-Path $embedTargetDir 'be-publisher-embed.h'
$featureArgs=if($PublisherArchives){@('--features','publisher-archives')}else{@()}
$featureCommand=if($PublisherArchives){' --features publisher-archives'}else{''}
foreach($spec in $targetSpecs){$spec.libraryPath=Join-Path $embedTargetDir "$($spec.target)/release/libwang_embed.so"}
$target='aarch64-linux-android'
$ndkVersion='27.2.12479018'
$requiredRustFlags='-C link-arg=-Wl,-z,max-page-size=16384'
$cargoCommand="cargo build --locked --release -p wang-embed --target $target$featureCommand"
$manifestPath=Join-Path $Root ".env_local/android/toolchain/wang-embed/android-native$flavor.json"

function Emit([object]$Value){$Value|ConvertTo-Json -Compress -Depth 12}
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
function Resolve-ManagedNdkFile([string]$Path,[string]$NdkRoot){
    $candidate=Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    if(!$candidate){throw "Managed NDK tool is missing: $Path"}
    try{
        if($candidate.LinkType -or ($candidate.Attributes -band [IO.FileAttributes]::ReparsePoint)){
            $resolved=$candidate.ResolveLinkTarget($true)
            if(!$resolved){throw "Cannot resolve managed NDK tool symlink: $Path"}
            $full=[IO.Path]::GetFullPath($resolved.FullName)
        }else{$full=[IO.Path]::GetFullPath($candidate.FullName)}
        $rootItem=Resolve-Path -LiteralPath $NdkRoot -ErrorAction Stop
        $rootFull=[IO.Path]::GetFullPath($rootItem.Path).TrimEnd([IO.Path]::DirectorySeparatorChar,[IO.Path]::AltDirectorySeparatorChar)
        $relative=[IO.Path]::GetRelativePath($rootFull,$full)
    }catch{throw "Cannot safely resolve managed NDK tool $Path : $($_.Exception.Message)"}
    $parentPrefix='..'+[IO.Path]::DirectorySeparatorChar
    $alternatePrefix='..'+[IO.Path]::AltDirectorySeparatorChar
    if([IO.Path]::IsPathRooted($relative) -or $relative -ceq '..' -or
        $relative.StartsWith($parentPrefix,[StringComparison]::Ordinal) -or
        $relative.StartsWith($alternatePrefix,[StringComparison]::Ordinal)){
        throw "Managed NDK tool symlink escapes the pinned NDK: $Path -> $full"
    }
    $final=Get-Item -LiteralPath $full -Force -ErrorAction Stop
    if($final -isnot [IO.FileInfo] -or $final.LinkType -or ($final.Attributes -band [IO.FileAttributes]::ReparsePoint)){
        throw "Managed NDK tool does not resolve to a regular file: $Path"
    }
    return $final.FullName
}
function Get-PlanTarget([Collections.IDictionary]$Spec){
    return [ordered]@{target=$Spec.target;abi=$Spec.abi;libraryPath=$Spec.libraryPath
        cargoCommand="cargo build --locked --release -p wang-embed --target $($Spec.target)$featureCommand"
        clangVariable=$Spec.ccVariable;arVariable=$Spec.arVariable
        linkerVariable=$Spec.linkerVariable;cargoArVariable=$Spec.cargoArVariable}
}
function Get-EmbedState([Collections.IDictionary]$Toolchain){
    $record=$null
    if(Test-RegularFile $manifestPath){
        try{$record=Get-Content -LiteralPath $manifestPath -Raw|ConvertFrom-Json -AsHashtable -DateKind String}catch{$record=$null}
    }
    $libraries=[Collections.Generic.List[object]]::new()
    foreach($spec in $targetSpecs){
        $exists=Test-RegularFile $spec.libraryPath
        $hash=if($exists){(Get-FileHash -LiteralPath $spec.libraryPath -Algorithm SHA256).Hash.ToLowerInvariant()}else{''}
        $saved=@()
        if($record -and $record.libraries){$saved=@($record.libraries|Where-Object {$_.target -ceq $spec.target})}
        $savedOne=if($saved.Count){$saved[0]}else{$null}
        $verified=$exists -and $savedOne -and $savedOne.librarySha256 -ceq $hash -and
            $savedOne.loadSegmentCount -gt 0 -and $savedOne.minimumLoadAlignment -ge 16384
        $libraryBytes=if($exists){(Get-Item -LiteralPath $spec.libraryPath).Length}else{0}
        $libraries.Add([ordered]@{target=$spec.target;abi=$spec.abi;libraryPath=$spec.libraryPath
            librarySha256=$hash;libraryBytes=$libraryBytes;built=[bool]$exists;verified=[bool]$verified
            loadSegmentCount=$(if($savedOne){$savedOne.loadSegmentCount}else{0})
            minimumLoadAlignment=$(if($savedOne){$savedOne.minimumLoadAlignment}else{0})})
    }
    $hasReleaseRecord=$record -and $record.Contains('wangReleaseTag') -and $record.Contains('wangReleaseCommit') -and $record.Contains('libraries')
    $manifestValid=$hasReleaseRecord -and $record.format -ceq 'be.android-embed-build/1' -and
        $record.host -ceq $Toolchain.host -and $record.ndkVersion -ceq $ndkVersion -and
        $record.wangCompilerSha256 -ceq $wangHash -and $record.wangReleaseTag -ceq $releaseTag -and
        $record.wangReleaseCommit -ceq $releaseCommit -and !$record.wangSourceDirty -and
        @($record.libraries).Count -eq $targetSpecs.Count
    if($PublisherArchives){
        $manifestValid=$manifestValid -and $publisherSupported -and $record.Contains('publisherHeaderSha256') -and
            (Test-RegularFile $publisherHeader) -and
            $record.publisherHeaderSha256 -ceq (Get-FileHash -LiteralPath $publisherHeader -Algorithm SHA256).Hash.ToLowerInvariant()
    }
    $verifiedAll=[bool]$manifestValid -and @($libraries|Where-Object {!$_.verified}).Count -eq 0
    $builtFromReleaseCommit=if($record -and $record.Contains('wangReleaseCommit')){[string]$record.wangReleaseCommit}else{''}
    return [ordered]@{
        ok=$true;action='status';format='be.android-embed/1';host=$Toolchain.host;target=$target
        targets=@($targetSpecs|ForEach-Object {Get-PlanTarget $_});ndkVersion=$ndkVersion
        toolchainInstalled=[bool]$Toolchain.installed;toolchainMissing=@($Toolchain.missing)
        built=(@($libraries|Where-Object {!$_.built}).Count -eq 0);verified=$verifiedAll
        libraries=@($libraries);libraryPath=$targetSpecs[0].libraryPath
        librarySha256=(@($libraries|Where-Object target -CEQ $target)[0].librarySha256)
        manifestPath=$manifestPath;wangCompilerPath=$wangItem.FullName;wangCompilerSha256=$wangHash
        wangSourceCommit=$releaseCommit;wangReleaseTag=$releaseTag;wangReleaseCommit=$releaseCommit
        wangCurrentCommit=$wangSourceCommit;wangSourceDirty=$wangSourceDirty
        builtFromWangSourceCommit=$builtFromReleaseCommit
        requiredLoadAlignment='0x4000';verifyAllLoadSegments=$true;readelf='managed-ndk-llvm-readelf'
        readelfSymlinkPolicy='resolve-final-target-under-pinned-ndk'
        publisherArchives=[bool]$PublisherArchives;publisherSupported=$publisherSupported;publisherHeader=$publisherHeader
        emulator=$false;systemJdk=$false
    }
}
function Get-LoadSegmentEvidence([string]$Readelf,[string]$Library){
    $lines=@(Invoke-BeProcess -FilePath $Readelf -ArgumentList @('-W','-l',$Library) -TimeoutSeconds 30 -MinFreeMiB 512 -SlotWaitSeconds 30)
    $loadLines=@(($lines -join [char]10) -split '\r?\n'|Where-Object {$_ -match '^\s*LOAD\s+'})
    if(!$loadLines.Count){throw "llvm-readelf found no LOAD segments in $Library"}
    $alignments=[Collections.Generic.List[int64]]::new()
    foreach($line in $loadLines){
        $parts=@($line.Trim() -split '\s+')
        $token=$parts[$parts.Count-1]
        if($token -notmatch '^0x[0-9a-fA-F]+$'){throw "Cannot parse LOAD alignment from llvm-readelf: $line"}
        $alignment=[Convert]::ToInt64($token.Substring(2),16)
        if($alignment -lt 16384 -or ($alignment%16384) -ne 0){throw "Android Embed LOAD segment is not aligned for 16 KB pages: $line"}
        $alignments.Add($alignment)
    }
    return [ordered]@{count=$alignments.Count;alignments=@($alignments);minimum=[int64](($alignments|Measure-Object -Minimum).Minimum)}
}

$planTargets=@($targetSpecs|ForEach-Object {Get-PlanTarget $_})
$cargoCommands=@($targetSpecs|ForEach-Object {"cargo build --locked --release -p wang-embed --target $($_.target)$featureCommand"})
$environment=@('ANDROID_NDK_HOME','RUSTFLAGS')
foreach($spec in $targetSpecs){$environment+=@($spec.ccVariable,$spec.arVariable,$spec.linkerVariable,$spec.cargoArVariable)}
$reportBase=[ordered]@{
    ok=$true;format='be.android-embed/1';target=$target;targets=$planTargets;ndkVersion=$ndkVersion
    libraryPath=$targetSpecs[0].libraryPath;librarySha256=''
    libraries=@($targetSpecs|ForEach-Object {[ordered]@{target=$_.target;abi=$_.abi;libraryPath=$_.libraryPath;librarySha256='';libraryBytes=0}})
    manifestPath=$manifestPath;wangCompilerPath=$wangItem.FullName;wangCompilerSha256=$wangHash
    wangSourceCommit=$releaseCommit;wangReleaseTag=$releaseTag;wangReleaseCommit=$releaseCommit
    wangCurrentCommit=$wangSourceCommit;wangSourceDirty=$wangSourceDirty
    cargoCommand=$cargoCommand;cargoCommands=$cargoCommands;rustTargets=@($targetSpecs|ForEach-Object {$_.target})
    rustTargetPolicy='add-only-when-missing';rustFlags=$requiredRustFlags;requiredLoadAlignment='0x4000'
    verifyAllLoadSegments=$true;readelf='managed-ndk-llvm-readelf'
    readelfSymlinkPolicy='resolve-final-target-under-pinned-ndk';environment=$environment
    publisherArchives=[bool]$PublisherArchives;publisherSupported=$publisherSupported;publisherHeader=$publisherHeader
    emulator=$false;systemJdk=$false
}

if($Action -ceq 'plan'){
    $toolchain=Invoke-Toolchain 'plan'
    $reportBase.host=$toolchain.host;$reportBase.toolchainRoot=$toolchain.toolchainRoot;$reportBase.sdkRoot=$toolchain.sdkRoot
    $reportBase.action='plan';Emit $reportBase;return
}
if($Action -ceq 'status'){
    $toolchain=Invoke-Toolchain 'status'
    $state=Get-EmbedState $toolchain
    $state.toolchainRoot=$toolchain.toolchainRoot;$state.sdkRoot=$toolchain.sdkRoot
    Emit $state;return
}

if(!$Force){
    $cachedToolchain=Invoke-Toolchain 'status'
    $cachedState=Get-EmbedState $cachedToolchain
    if($cachedToolchain.installed -and $cachedState.verified){
        $cachedState.action='build';$cachedState.cache='hit';Emit $cachedState;return
    }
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
$ndkTools=[ordered]@{}
foreach($spec in $targetSpecs){
    $clang=Join-Path $bin ($spec.clangBase+$clangSuffix)
    $ar=Join-Path $bin ("llvm-ar"+$suffix)
    foreach($path in $clang,$ar){if(!(Test-RegularFile $path)){throw "Pinned NDK tool is missing or linked: $path"}}
    $ndkTools[$spec.target]=[ordered]@{clang=$clang;ar=$ar}
}
$readelfLinkPath=Join-Path $bin ("llvm-readelf"+$suffix)
$readelfPath=Resolve-ManagedNdkFile $readelfLinkPath $ndk

$cargoCommandInfo=Get-Command cargo -CommandType Application -ErrorAction SilentlyContinue|Select-Object -First 1
if(!$cargoCommandInfo){throw 'Cargo is unavailable; install the Rust build toolchain before building wang-embed'}
$cargo=$cargoCommandInfo.Source
$rustupCommand=Get-Command rustup -CommandType Application -ErrorAction SilentlyContinue|Select-Object -First 1
if(!$rustupCommand){throw 'rustup is unavailable; the Android Rust targets cannot be provisioned'}
$rustup=$rustupCommand.Source
Push-Location -LiteralPath $wangRepo
try{
    foreach($spec in $targetSpecs){
        $installed=@(Invoke-BeProcess -FilePath $rustup -ArgumentList @('target','list','--installed') -TimeoutSeconds 60 -MinFreeMiB 512 -SlotWaitSeconds 30 |
            ForEach-Object {([string]$_).Trim()}|Where-Object {$_})
        if($installed -notcontains $spec.target){
            Write-Host "Installing missing Rust target $($spec.target)"
            Invoke-BeProcess -FilePath $rustup -ArgumentList @('target','add',$spec.target) -TimeoutSeconds 900 -MinFreeMiB 512 -SlotWaitSeconds 30
        }
    }
}finally{Pop-Location}

$oldRustFlags=[Environment]::GetEnvironmentVariable('RUSTFLAGS',[EnvironmentVariableTarget]::Process)
if($oldRustFlags -match 'max-page-size=([0-9]+)' -and $Matches[1] -ne '16384'){
    throw 'RUSTFLAGS already contains a conflicting max-page-size; expected 16384'
}
$rustFlags=if([string]::IsNullOrWhiteSpace($oldRustFlags)){$requiredRustFlags}
    elseif($oldRustFlags.Contains('max-page-size=16384')){$oldRustFlags}
    else{($oldRustFlags.Trim()+' '+$requiredRustFlags)}
$environment=[ordered]@{ANDROID_NDK_HOME=$ndk;RUSTFLAGS=$rustFlags;CARGO_TARGET_DIR=$embedTargetDir}
foreach($spec in $targetSpecs){
    $tools=$ndkTools[$spec.target]
    $environment[$spec.ccVariable]=$tools.clang;$environment[$spec.arVariable]=$tools.ar
    $environment[$spec.linkerVariable]=$tools.clang;$environment[$spec.cargoArVariable]=$tools.ar
}
$previous=[ordered]@{}
foreach($name in $environment.Keys){$previous[$name]=[Environment]::GetEnvironmentVariable($name,[EnvironmentVariableTarget]::Process)}
$sourceTemp=[IO.Directory]::CreateTempSubdirectory('be-wang-embed-release-').FullName
$sourceDir=Join-Path $sourceTemp 'source'
$archive=Join-Path $sourceTemp 'wang-release.tar'
[void][IO.Directory]::CreateDirectory($sourceDir)
$libraries=[Collections.Generic.List[object]]::new()
$publisherHeaderSha256=''
$timer=[Diagnostics.Stopwatch]::StartNew()
try{
    & $git.Source --no-replace-objects -C $wangRepo -c core.autocrlf=false archive '--format=tar' "--output=$archive" $releaseCommit
    if($LASTEXITCODE -or !(Test-RegularFile $archive)){throw "Could not archive matching Wang Release source $releaseTag"}
    $tar=Get-Command tar -CommandType Application -ErrorAction SilentlyContinue|Select-Object -First 1
    if(!$tar){throw 'tar is required to materialize the pinned Wang Release source archive'}
    & $tar.Source '-xf' $archive '-C' $sourceDir
    if($LASTEXITCODE -or !(Test-Path -LiteralPath (Join-Path $sourceDir 'Cargo.lock') -PathType Leaf) -or
       !(Test-Path -LiteralPath (Join-Path $sourceDir 'crates/wang-embed/Cargo.toml') -PathType Leaf)){
        throw "Pinned Wang Release source archive is incomplete: $releaseTag"
    }
    foreach($name in $environment.Keys){[Environment]::SetEnvironmentVariable($name,[string]$environment[$name],[EnvironmentVariableTarget]::Process)}
    Push-Location -LiteralPath $sourceDir
    try{
        foreach($spec in $targetSpecs){
            Write-Host "Building wang-embed for $($spec.target) ($($spec.abi))"
            Invoke-BeProcess -FilePath $cargo -ArgumentList (@('build','--locked','--release','-p','wang-embed','--target',$spec.target)+$featureArgs) `
                -TimeoutSeconds 3600 -MinFreeMiB 2048 -SlotWaitSeconds 30
            if(!(Test-RegularFile $spec.libraryPath)){throw "Cargo completed without a regular Android wang-embed library: $($spec.libraryPath)"}
            $evidence=Get-LoadSegmentEvidence $readelfLinkPath $spec.libraryPath
            if($PublisherArchives){
                $exports=(Invoke-BeProcess $readelfPath @('--dyn-syms','--wide',$spec.libraryPath) 30 -SlotWaitSeconds 25) -join "`n"
                foreach($symbol in 'enable_signed_updates','apply_signed_update','signed_update_epoch'){
                    if($exports -notmatch "(?m)\s+wang_embed_$symbol\s*$"){throw "Missing Android protected SDK symbol: $symbol"}
                }
            }
            $libraryHash=(Get-FileHash -LiteralPath $spec.libraryPath -Algorithm SHA256).Hash.ToLowerInvariant()
            $libraries.Add([ordered]@{target=$spec.target;abi=$spec.abi;libraryPath=$spec.libraryPath
                libraryBytes=(Get-Item -LiteralPath $spec.libraryPath).Length;librarySha256=$libraryHash
                loadSegmentCount=$evidence.count;loadAlignments=$evidence.alignments;minimumLoadAlignment=$evidence.minimum})
        }
    }finally{Pop-Location}
    if($PublisherArchives){
        $header=Join-Path $sourceDir 'examples/embed/wang_embed.h'
        if(!(Test-RegularFile $header) -or !(Select-String -LiteralPath $header -Pattern 'WangProtectedUpdateConfig' -Quiet)){
            throw 'Approved Wang source does not contain the protected update header'
        }
        [IO.File]::WriteAllBytes($publisherHeader,[IO.File]::ReadAllBytes($header))
        $publisherHeaderSha256=(Get-FileHash -LiteralPath $publisherHeader -Algorithm SHA256).Hash.ToLowerInvariant()
    }
}finally{
    $timer.Stop()
    foreach($name in $previous.Keys){[Environment]::SetEnvironmentVariable($name,$previous[$name],[EnvironmentVariableTarget]::Process)}
    $tempInfo=Get-Item -LiteralPath $sourceTemp -Force -ErrorAction SilentlyContinue
    $tempRoot=[IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetTempPath())
    if($tempInfo -and !$tempInfo.LinkType -and $tempInfo.Parent.FullName -ceq $tempRoot -and
       $tempInfo.Name.StartsWith('be-wang-embed-release-',[StringComparison]::Ordinal)){
        Remove-Item -LiteralPath $tempInfo.FullName -Recurse -Force
    }
}

$record=[ordered]@{
    format='be.android-embed-build/1';host=$toolchain.host;ndkVersion=$ndkVersion;wangCompilerPath=$wangItem.FullName
    wangSourceCommit=$releaseCommit;wangReleaseCommit=$releaseCommit;wangReleaseTag=$releaseTag;wangReleaseVersion=$releaseVersion
    wangCurrentCommit=$wangSourceCommit;wangSourceDirty=$false
    wangCompilerSha256=$wangHash;cargoPath=$cargo;cargoCommands=$cargoCommands;ndkRoot=$ndk;readelfPath=$readelfPath
    rustFlags=$rustFlags;requiredLoadAlignment='0x4000';libraries=@($libraries)
    builtAt=[DateTimeOffset]::UtcNow.ToString('O');durationSeconds=[math]::Round($timer.Elapsed.TotalSeconds,3)
}
if($PublisherArchives){$record.publisherHeaderSha256=$publisherHeaderSha256}
[void][IO.Directory]::CreateDirectory((Split-Path -Parent $manifestPath))
$temp="$manifestPath.$PID.tmp"
[IO.File]::WriteAllText($temp,($record|ConvertTo-Json -Compress -Depth 12),[Text.UTF8Encoding]::new($false))
Move-Item -LiteralPath $temp -Destination $manifestPath -Force
$reportBase.action='build';$reportBase.host=$toolchain.host;$reportBase.toolchainRoot=$toolchain.toolchainRoot
$reportBase.sdkRoot=$toolchain.sdkRoot;$reportBase.ndkRoot=$ndk;$reportBase.readelfPath=$readelfPath
$reportBase.cargoPath=$cargo;$reportBase.rustFlags=$rustFlags;$reportBase.libraries=@($libraries)
$reportBase.librarySha256=(@($libraries|Where-Object target -CEQ $target)[0].librarySha256)
$reportBase.durationSeconds=$record.durationSeconds;Emit $reportBase
