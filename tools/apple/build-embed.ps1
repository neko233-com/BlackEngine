#requires -Version 7.7
[CmdletBinding()]
param(
    [ValidateSet('Plan','Status','Ensure','Build')][string]$Action='Status',
    # An inspection-only path override used by the offline status test.
    [string]$TargetRoot='',
    [switch]$PublisherArchives
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$repoRoot=Split-Path (Split-Path $PSScriptRoot)
$wangRoot=[IO.Path]::GetFullPath((Join-Path $repoRoot '../wang'))
. "$repoRoot/tools/wang.ps1"
$wangExe=Get-Wang
$pin=Get-BeEmbedSource $wangRoot $wangExe
$release=$pin.Version
$compilerVersion=$pin.CompilerVersion
$embedCargo=(& git --no-replace-objects -C $wangRoot show "$($pin.Commit):crates/wang-embed/Cargo.toml" | Out-String)
if($LASTEXITCODE -ne 0){throw "Cannot inspect approved Apple Embed source $($pin.Label)"}
$publisherAvailable=$embedCargo -cmatch '(?m)^publisher-archives\s*='
$profileSuffix=if($PublisherArchives){'-publisher'}else{''}
$defaultTargetRoot=[IO.Path]::GetFullPath((Join-Path $wangRoot "target/be-apple-embed-$release$profileSuffix"))
if(!$TargetRoot){$TargetRoot=$defaultTargetRoot}else{$TargetRoot=[IO.Path]::GetFullPath($TargetRoot)}
$abiHeader=Join-Path $repoRoot 'tools/ios/WangEmbed.h'
$triples=@(if($PublisherArchives){'aarch64-apple-darwin'}else{'aarch64-apple-ios-sim';'aarch64-apple-ios';'aarch64-apple-darwin'})
$publisherSymbols=@('_wang_embed_enable_signed_updates','_wang_embed_apply_signed_update','_wang_embed_signed_update_epoch')
$manifestPath=Join-Path $TargetRoot 'be-embed-release.json'
$macRuntimePath=Join-Path $TargetRoot 'aarch64-apple-darwin/release/libwang_embed.dylib'
$rows=@(foreach($triple in $triples){
    [ordered]@{triple=$triple;library=(Join-Path $TargetRoot "$triple/release/libwang_embed.a")}
})

function Read-EmbedStatus([object[]]$Targets){
    $result=@(foreach($target in $Targets){
        $file=Get-Item -LiteralPath $target.library -Force -ErrorAction SilentlyContinue
        $present=$null -ne $file -and !$file.PSIsContainer -and !$file.LinkType -and
            !($file.Attributes -band [IO.FileAttributes]::ReparsePoint) -and $file.Length -gt 0
        $hash=if($present){(Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant()}else{''}
        [ordered]@{triple=$target.triple;library=$target.library;present=$present
            bytes=$(if($present){$file.Length}else{0});sha256=$hash}
    })
    $missing=@($result | Where-Object {!$_.present} | ForEach-Object {$_.triple})
    $runtimeFile=Get-Item -LiteralPath $macRuntimePath -Force -ErrorAction SilentlyContinue
    $runtimePresent=$null -ne $runtimeFile -and !$runtimeFile.PSIsContainer -and !$runtimeFile.LinkType -and
        !($runtimeFile.Attributes -band [IO.FileAttributes]::ReparsePoint) -and $runtimeFile.Length -gt 0
    $runtimeSha=if($runtimePresent){(Get-FileHash -LiteralPath $runtimeFile.FullName -Algorithm SHA256).Hash.ToLowerInvariant()}else{''}
    $manifest=$null
    $manifestValid=$false
    $compilerValid=$false
    $tagValid=$false
    $hashesValid=$false
    $headerValid=$false
    $reason='manifest-missing'
    $manifestFile=Get-Item -LiteralPath $manifestPath -Force -ErrorAction SilentlyContinue
    if($manifestFile -and !$manifestFile.PSIsContainer -and !$manifestFile.LinkType -and
        !($manifestFile.Attributes -band [IO.FileAttributes]::ReparsePoint) -and $manifestFile.Length -le 65536){
        try{
            $manifest=Get-Content -LiteralPath $manifestFile.FullName -Raw | ConvertFrom-Json -AsHashtable -DateKind String
            $receiptPublisher=$manifest.macosRuntime['publisherArchives']
            $profileValid=if($null -eq $receiptPublisher){!$PublisherArchives}else{
                $receiptPublisher -is [bool] -and $receiptPublisher -eq [bool]$PublisherArchives
            }
            $manifestValid=$profileValid -and $manifest.format -ceq 'be.apple-embed-release/1' -and $manifest.wangVersion -ceq $release -and
                $manifest.wangTag -ceq $pin.Label -and $manifest.tagCommit -match '\A[0-9a-f]{40}\z' -and
                $manifest.compiler.path -ceq [IO.Path]::GetFullPath($wangExe) -and
                $manifest.compiler.sha256 -match '\A[0-9a-f]{64}\z' -and $manifest.compiler.version -ceq $compilerVersion -and
                $manifest.abiVersion -eq 2 -and $manifest.headerSha256 -match '\A[0-9a-f]{64}\z' -and
                $manifest.macosRuntime.path -ceq 'aarch64-apple-darwin/release/libwang_embed.dylib' -and
                $manifest.macosRuntime.sha256 -match '\A[0-9a-f]{64}\z' -and $manifest.macosRuntime.bytes -gt 0 -and
                @($manifest.targets).Count -eq $Targets.Count
            if(!$manifestValid){$reason='manifest-invalid'}
        }catch{$manifestValid=$false;$reason='manifest-invalid'}
    }
    if($manifestValid){
        $currentHeader=Get-Item -LiteralPath $abiHeader -Force -ErrorAction SilentlyContinue
        if($currentHeader -and !$currentHeader.PSIsContainer -and !$currentHeader.LinkType -and
            !($currentHeader.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            $headerValid=(Get-FileHash -LiteralPath $currentHeader.FullName -Algorithm SHA256).Hash.ToLowerInvariant() -ceq $manifest.headerSha256
        }
        $manifestTargetMap=@{}
        foreach($entry in @($manifest.targets)){$manifestTargetMap[[string]$entry.triple]=$entry}
        $hashesValid=$true
        foreach($actual in $result){
            $declared=$manifestTargetMap[[string]$actual.triple]
            $relative="$($actual.triple)/release/libwang_embed.a"
            if(!$declared -or $declared.path -cne $relative -or !$actual.present -or
                $declared.bytes -ne $actual.bytes -or $declared.sha256 -cne $actual.sha256){$hashesValid=$false}
        }
        if(!$headerValid){$reason='embed-abi-header-mismatch'}
        elseif($hashesValid){$reason='compiler-check-pending'}else{$reason='library-hash-mismatch'}
        if($hashesValid -and $headerValid){
            try{
                if(!(Get-Command Get-Wang -ErrorAction SilentlyContinue)){. (Join-Path $repoRoot 'scripts/guard.ps1')}
                $currentWang=[IO.Path]::GetFullPath((Get-Wang))
                $versionText=(& $currentWang --version 2>&1 | Out-String).Trim()
                $currentHash=if($LASTEXITCODE -eq 0){(Get-FileHash -LiteralPath $currentWang -Algorithm SHA256).Hash.ToLowerInvariant()}else{''}
                $compilerValid=$currentWang -ceq [IO.Path]::GetFullPath($wangExe) -and
                    $versionText -ceq "wang $compilerVersion" -and $currentHash -ceq $manifest.compiler.sha256
            }catch{$compilerValid=$false}
            if(!$compilerValid){$reason='compiler-hash-mismatch'}
        }
        if($hashesValid -and $compilerValid){
            try{
                $git=Get-Command git -ErrorAction Stop
                $tagValid=$pin.Commit -ceq $manifest.tagCommit
            }catch{$tagValid=$false}
            if(!$tagValid){$reason='source-tag-mismatch'}else{$reason='verified'}
        }
    }
    $runtimeValid=$manifestValid -and $runtimePresent -and $manifest.macosRuntime.bytes -eq $runtimeFile.Length -and
        $manifest.macosRuntime.sha256 -ceq $runtimeSha
    if($manifestValid -and !$runtimeValid){$reason='macos-runtime-hash-mismatch'}
    $installed=$manifestValid -and $hashesValid -and $runtimeValid -and $headerValid -and $compilerValid -and $tagValid -and $missing.Count -eq 0
    if($PublisherArchives -and !$publisherAvailable){$installed=$false;$reason='publisher-archives-unavailable'}
    [ordered]@{ok=$true;format='be.apple-embed-toolchain/1';action='status';wangVersion=$release;wangTag=$pin.Label
        publisherArchives=[bool]$PublisherArchives;publisherAvailable=$publisherAvailable
        targetRoot=$TargetRoot;manifestPath=$manifestPath;manifestRequired=$true;manifestPresent=($null -ne $manifestFile)
        installed=$installed;missing=$missing;reason=$reason;manifestValid=$manifestValid;compilerValid=$compilerValid
        tagValid=$tagValid;hashesValid=$hashesValid;abiVersion=2;headerSha256=$(if($manifest){$manifest.headerSha256}else{''})
        headerValid=$headerValid;compiler=$(if($manifest){$manifest.compiler}else{$null})
        tagCommit=$(if($manifest){$manifest.tagCommit}else{''})
        macosRuntime=[ordered]@{path=$macRuntimePath;present=$runtimePresent;bytes=$(if($runtimePresent){$runtimeFile.Length}else{0})
            sha256=$runtimeSha;valid=$runtimeValid;publisherArchives=($installed -and [bool]$PublisherArchives)}
        manifest=$manifest;targets=$result}
}

if($Action -ceq 'Plan'){
    $links=[ordered]@{}
    if(!$PublisherArchives){
        $links.iosSourceExport=[ordered]@{environment='BE_WANG_EMBED_LIB';library=$rows[0].library}
        $links.iosDevice=[ordered]@{argument='-EmbedLib';library=$rows[1].library}
    }
    $links.macosArm64=[ordered]@{library=(Join-Path $TargetRoot 'aarch64-apple-darwin/release/libwang_embed.a')
        runtime=$macRuntimePath;bundlePath='Contents/Frameworks/libwang_embed.dylib';loader='bundle-local only'}
    [ordered]@{ok=$true;format='be.apple-embed-toolchain/1';action='plan';wangVersion=$release;wangTag=$pin.Label;tagCommit=$pin.Commit
        publisherArchives=[bool]$PublisherArchives;publisherAvailable=$publisherAvailable
        wangRoot=$wangRoot;wangExe=$wangExe;sourceMode='git-archive';targetRoot=$TargetRoot
        buildHost='macos-arm64';cargoTargetDir='CARGO_TARGET_DIR';cargoPackage='wang-embed';crateType='staticlib'
        abiHeader='tools/ios/WangEmbed.h';abiVersion=2;usesDirtyCheckout=$false;cleansTarget=$false;manifestPath=$manifestPath;targets=$rows
        macosRuntime=$macRuntimePath;links=$links}|ConvertTo-Json -Depth 6 -Compress
    return
}
if($Action -ceq 'Status'){
    Read-EmbedStatus $rows | ConvertTo-Json -Depth 5 -Compress
    return
}
if($PublisherArchives -and !$publisherAvailable){
    throw "[blocked] Approved Wang source $($pin.Label) lacks the macOS Embed publisher-archives feature."
}
if($Action -ceq 'Ensure'){
    $status=Read-EmbedStatus $rows
    if($status.installed){$status.action='ensure';$status|ConvertTo-Json -Depth 5 -Compress;return}
    if($TargetRoot -cne $defaultTargetRoot){throw 'Ensure only builds the fixed sibling Wang target directory'}
    & $PSCommandPath -Action Build -PublisherArchives:$PublisherArchives
    return
}

if($PSBoundParameters.ContainsKey('TargetRoot') -and $TargetRoot -cne $defaultTargetRoot){
    throw "Build output is fixed at ../wang/target/be-apple-embed-$release$profileSuffix"
}
if(!$IsMacOS -or [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne [Runtime.InteropServices.Architecture]::Arm64){
    throw 'Apple Embed Release builds require a macOS arm64 host with Apple toolchains.'
}
if(!$env:DEVELOPER_DIR){
    $candidate='/Applications/Xcode.app/Contents/Developer'
    if(Test-Path -LiteralPath $candidate -PathType Container){$env:DEVELOPER_DIR=$candidate}
}
if(!$env:DEVELOPER_DIR -or !(Test-Path -LiteralPath $env:DEVELOPER_DIR -PathType Container)){
    throw 'Apple Embed Release builds require DEVELOPER_DIR pointing at Xcode.app.'
}
. (Join-Path $repoRoot 'scripts/guard.ps1')
$resolvedWang=Get-Wang
$resolvedWang=[IO.Path]::GetFullPath($resolvedWang)
if($resolvedWang -cne [IO.Path]::GetFullPath($wangExe)){throw 'The selected Wang Release compiler path changed during SDK preparation'}
if(!(Test-Path -LiteralPath $resolvedWang -PathType Leaf)){throw "Wang Release compiler missing: $resolvedWang"}
$versionText=(& $resolvedWang --version 2>&1 | Out-String).Trim()
if($LASTEXITCODE -ne 0 -or $versionText -cne "wang $compilerVersion"){
    throw "Expected Wang Release ${compilerVersion} at $resolvedWang; got: $versionText"
}
$compilerSha=(Get-FileHash -LiteralPath $resolvedWang -Algorithm SHA256).Hash.ToLowerInvariant()
$git=Get-Command git -ErrorAction Stop
$cargo=Get-Command cargo -ErrorAction Stop
$tagCommit=$pin.Commit
$work=[IO.Directory]::CreateTempSubdirectory('be-apple-embed-').FullName
$archive=Join-Path $work 'wang-source.zip'
$source=Join-Path $work 'source'
try{
    [void][IO.Directory]::CreateDirectory($source)
    & $git.Source --no-replace-objects -C $wangRoot -c core.autocrlf=false archive --format=zip "--output=$archive" $tagCommit
    if($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $archive -PathType Leaf)){throw 'git archive pinned source failed'}
    Expand-Archive -LiteralPath $archive -DestinationPath $source
    $cargoManifest=Join-Path $source 'Cargo.toml'
    if(!(Test-Path -LiteralPath $cargoManifest -PathType Leaf)){throw 'Archived Wang source has no Cargo.toml'}
    $tagHeader=Join-Path $source 'examples/embed/wang_embed.h'
    if(!(Test-Path -LiteralPath $tagHeader -PathType Leaf) -or !(Test-Path -LiteralPath $abiHeader -PathType Leaf)){
        throw 'Pinned Wang Embed ABI header is missing.'
    }
    $tagHeaderSha=(Get-FileHash -LiteralPath $tagHeader -Algorithm SHA256).Hash.ToLowerInvariant()
    $blackEngineHeaderSha=(Get-FileHash -LiteralPath $abiHeader -Algorithm SHA256).Hash.ToLowerInvariant()
    if($tagHeaderSha -cne $blackEngineHeaderSha -or
        !(Select-String -LiteralPath $abiHeader -Pattern '^#define WANG_EMBED_ABI_VERSION 2$' -Quiet)){
        throw 'BlackEngine WangEmbed.h does not match the pinned source ABI 2 header.'
    }
    $oldTarget=$env:CARGO_TARGET_DIR
    try{
        $env:CARGO_TARGET_DIR=$defaultTargetRoot
        [void][IO.Directory]::CreateDirectory($defaultTargetRoot)
        Push-Location -LiteralPath $source
        try{
            $envKeys=@('SDKROOT','IPHONEOS_DEPLOYMENT_TARGET','IPHONESIMULATOR_DEPLOYMENT_TARGET','MACOSX_DEPLOYMENT_TARGET')+
                @($triples|ForEach-Object {'CARGO_TARGET_'+$_.ToUpperInvariant().Replace('-','_')+'_LINKER'})
            $oldAppleEnv=@{}
            foreach($key in $envKeys){$oldAppleEnv[$key]=[Environment]::GetEnvironmentVariable($key,'Process')}
            foreach($triple in $triples){
                $sdkName=switch($triple){
                    'aarch64-apple-ios-sim' {'iphonesimulator';break}
                    'aarch64-apple-ios' {'iphoneos';break}
                    'aarch64-apple-darwin' {'macosx';break}
                }
                $sdkPath=(& xcrun --sdk $sdkName --show-sdk-path 2>&1 | Select-Object -Last 1).ToString().Trim()
                if($LASTEXITCODE -ne 0 -or !$sdkPath -or !(Test-Path -LiteralPath $sdkPath -PathType Container)){
                    throw "Xcode SDK unavailable for $triple ($sdkName): $sdkPath"
                }
                $clang=(& xcrun --sdk $sdkName --find clang 2>&1 | Select-Object -Last 1).ToString().Trim()
                if($LASTEXITCODE -ne 0 -or !$clang -or !(Test-Path -LiteralPath $clang -PathType Leaf)){
                    throw "Xcode clang unavailable for $triple ($sdkName)"
                }
                $env:SDKROOT=$sdkPath
                $linkerKey='CARGO_TARGET_'+$triple.ToUpperInvariant().Replace('-','_')+'_LINKER'
                Set-Item -Path "Env:$linkerKey" -Value $clang
                if($triple -in 'aarch64-apple-ios','aarch64-apple-ios-sim'){
                    $env:IPHONEOS_DEPLOYMENT_TARGET='16.0'
                    $env:IPHONESIMULATOR_DEPLOYMENT_TARGET='16.0'
                }else{$env:MACOSX_DEPLOYMENT_TARGET='11.0'}
                Write-Host "Apple Embed ${release}: cargo build wang-embed --target $triple"
                $errorLog=Join-Path $work "$triple.stderr.log"
                $cargoArgs=@('build','--locked','-p','wang-embed','--lib','--release','--target',$triple)
                if($PublisherArchives -and $triple -ceq 'aarch64-apple-darwin'){
                    $cargoArgs+=@('--features','publisher-archives')
                }
                try{
                    Invoke-BeProcess $cargo.Source $cargoArgs `
                        1800 -SlotWaitSeconds 30 -ErrorFile $errorLog | ForEach-Object {Write-Verbose $_}
                }catch{
                    if(Test-Path -LiteralPath $errorLog){Get-Content -LiteralPath $errorLog -Tail 40 | ForEach-Object {Write-Host $_}}
                    throw
                }
                $output=Join-Path $defaultTargetRoot "$triple/release/libwang_embed.a"
                $file=Get-Item -LiteralPath $output -Force -ErrorAction SilentlyContinue
                if(!$file -or $file.PSIsContainer -or $file.Length -le 0){throw "Missing staticlib output: $output"}
                $arch=(& xcrun lipo -archs $output 2>&1 | Select-Object -Last 1).ToString().Trim()
                if($LASTEXITCODE -ne 0 -or $arch -cne 'arm64'){throw "Static Embed library is not arm64-only: $output ($arch)"}
                if($triple -in 'aarch64-apple-ios','aarch64-apple-ios-sim'){
                    # Inspect linked Mach-O symbols. Rust's embedded LLVM bitcode can be
                    # newer than the reader in the installed Apple developer tools.
                    $symbols=@(& xcrun nm --no-llvm-bc -gU $output 2>$null | Select-String ' _wang_embed_' | ForEach-Object {$_.Line})
                    if($LASTEXITCODE -ne 0 -or !($symbols -cmatch ' _wang_embed_call$') -or
                       ($symbols -cmatch ' _wang_embed_(enable_signed_updates|apply_signed_update|signed_update_epoch)$')){
                        throw "The iOS resource-only Player requires the standard Embed ABI without publisher activation: $triple"
                    }
                }
            }
            $runtime=Get-Item -LiteralPath $macRuntimePath -Force -ErrorAction SilentlyContinue
            if(!$runtime -or $runtime.PSIsContainer -or $runtime.Length -le 0){throw "Missing macOS Embed dylib: $macRuntimePath"}
            $runtimeArch=(& xcrun lipo -archs $macRuntimePath 2>&1 | Select-Object -Last 1).ToString().Trim()
            if($LASTEXITCODE -ne 0 -or $runtimeArch -cne 'arm64'){throw "Embed dylib is not arm64-only: $runtimeArch"}
            $exports=(& xcrun nm -gU $macRuntimePath | Out-String)
            if($LASTEXITCODE -ne 0){throw 'Cannot verify macOS Embed SDK exports'}
            foreach($symbol in $publisherSymbols){
                $present=$exports -cmatch ('(?m)[ \t]'+[regex]::Escape($symbol)+'[ \t]*\r?$')
                if($present -ne [bool]$PublisherArchives){
                    throw 'macOS Embed dylib exports differ from the selected publisher profile'
                }
            }
            foreach($key in $envKeys){
                if($null -eq $oldAppleEnv[$key]){Remove-Item -LiteralPath "Env:$key" -ErrorAction SilentlyContinue}
                else{Set-Item -Path "Env:$key" -Value $oldAppleEnv[$key]}
            }
        }finally{
            foreach($key in $envKeys){
                if($oldAppleEnv.ContainsKey($key)){
                    if($null -eq $oldAppleEnv[$key]){Remove-Item -LiteralPath "Env:$key" -ErrorAction SilentlyContinue}
                    else{Set-Item -Path "Env:$key" -Value $oldAppleEnv[$key]}
                }
            }
            Pop-Location
        }
    }finally{
        if($null -eq $oldTarget){Remove-Item Env:CARGO_TARGET_DIR -ErrorAction SilentlyContinue}else{$env:CARGO_TARGET_DIR=$oldTarget}
    }
    $libraryRecords=@(foreach($row in $rows){
        $output=Join-Path $defaultTargetRoot "$($row.triple)/release/libwang_embed.a"
        $file=Get-Item -LiteralPath $output -Force
        [ordered]@{triple=$row.triple;path="$($row.triple)/release/libwang_embed.a";bytes=$file.Length
            sha256=(Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant()}
    })
    $runtime=Get-Item -LiteralPath $macRuntimePath -Force
    if((Get-FileHash -LiteralPath $resolvedWang -Algorithm SHA256).Hash.ToLowerInvariant() -cne $compilerSha){
        throw 'Wang Release changed during the Apple SDK build. The SDK receipt was not published.'
    }
    $releaseManifest=[ordered]@{format='be.apple-embed-release/1';wangVersion=$release;wangTag=$pin.Label;tagCommit=$tagCommit
        abiVersion=2;headerSha256=$blackEngineHeaderSha
        macosRuntime=[ordered]@{path='aarch64-apple-darwin/release/libwang_embed.dylib';bytes=$runtime.Length
            sha256=(Get-FileHash -LiteralPath $runtime.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
            publisherArchives=[bool]$PublisherArchives}
        compiler=[ordered]@{path=$resolvedWang;version=$compilerVersion;sha256=$compilerSha};targets=$libraryRecords}
    $manifestTemp="$manifestPath.$PID.tmp"
    [IO.File]::WriteAllText($manifestTemp,($releaseManifest|ConvertTo-Json -Depth 6 -Compress),[Text.UTF8Encoding]::new($false))
    [IO.File]::Move($manifestTemp,$manifestPath,$true)
    $status=Read-EmbedStatus $rows
    if(!$status.installed){throw "Apple Embed build incomplete or provenance mismatch: $($status.reason)"}
    $status.action='build'
    $status|ConvertTo-Json -Depth 5 -Compress
}finally{
    if(Test-Path -LiteralPath $work){Remove-Item -LiteralPath $work -Recurse -Force}
}
