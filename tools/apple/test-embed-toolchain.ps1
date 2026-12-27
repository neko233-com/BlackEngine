#requires -Version 7.7
# Offline-only checks. Plan and status must never invoke Cargo or create outputs.
$ErrorActionPreference='Stop'
$root=Split-Path (Split-Path $PSScriptRoot)
$tool=Join-Path $PSScriptRoot 'build-embed.ps1'
$work=Join-Path $root "build/apple-embed-toolchain-test/$([guid]::NewGuid().ToString('N'))"
$targetRoot=Join-Path $work 'target'
[void][IO.Directory]::CreateDirectory($work)
. "$root/tools/wang.ps1"
$sourcePin=Get-BeEmbedSource (Join-Path (Split-Path $root) 'wang') (Get-Wang)
try{
    if(!(Test-Path -LiteralPath $tool -PathType Leaf)){throw 'Missing Apple embed builder'}
    $plan=& $tool -Action Plan -TargetRoot $targetRoot | ConvertFrom-Json -AsHashtable
    $triples=@('aarch64-apple-ios-sim','aarch64-apple-ios','aarch64-apple-darwin')
    if($plan.format -cne 'be.apple-embed-toolchain/1' -or $plan.wangVersion -cne $sourcePin.Version -or $plan.abiVersion -ne 2 -or
        $plan.wangTag -cne $sourcePin.Label -or $plan.targets.Count -ne $triples.Count){throw 'Invalid Apple embed plan header'}
    if($plan.links.iosSourceExport.environment -cne 'BE_WANG_EMBED_LIB' -or
        $plan.links.iosDevice.argument -cne '-EmbedLib'){throw 'Wrong iOS embed linker selection contract'}
    if($plan.links.macosArm64.runtime -cne $plan.macosRuntime -or
        $plan.links.macosArm64.bundlePath -cne 'Contents/Frameworks/libwang_embed.dylib' -or
        $plan.links.macosArm64.loader -cne 'bundle-local only'){throw 'Wrong bundled macOS Embed runtime contract'}
    foreach($entry in 'build-sim.ps1','build-ipa.ps1'){
        $source=Get-Content -LiteralPath (Join-Path (Join-Path $root 'tools/ios') $entry) -Raw
        if(!$source.Contains("Join-Path `$PSScriptRoot 'embed-lock.ps1'") -or $source.Contains("Join-Path `$work 'embed-lock.ps1'")){
            throw "iOS $entry must load the trusted repository verifier"
        }
    }
    $project=Get-Content -LiteralPath (Join-Path $root 'tools/ios/project.yml') -Raw
    if(!$project.Contains('ARCHS: arm64') -or !$project.Contains("IPHONEOS_DEPLOYMENT_TARGET: '16.0'")){
        throw 'iOS Xcode project must remain arm64 with deployment target 16.0'
    }
    for($i=0;$i -lt $triples.Count;$i++){
        $row=$plan.targets[$i]
        $expected=Join-Path $targetRoot "$($triples[$i])/release/libwang_embed.a"
        if($row.triple -cne $triples[$i] -or $row.library -cne $expected){throw "Wrong output for $($triples[$i])"}
    }
    if(Test-Path -LiteralPath $targetRoot){throw 'Plan created an output directory'}
    $empty=& $tool -Action Status -TargetRoot $targetRoot | ConvertFrom-Json -AsHashtable
    if($empty.installed -ne $false -or $empty.targets.Count -ne $triples.Count -or
        @($empty.targets | Where-Object {$_.present}).Count){throw 'Empty status reported built libraries'}
    if(Test-Path -LiteralPath $targetRoot){throw 'Status created an output directory'}
    foreach($triple in $triples){
        $path=Join-Path $targetRoot "$triple/release/libwang_embed.a"
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path))
        [IO.File]::WriteAllBytes($path,[Text.Encoding]::ASCII.GetBytes("archive:$triple"))
    }
    $runtimePath=Join-Path $targetRoot 'aarch64-apple-darwin/release/libwang_embed.dylib'
    [IO.File]::WriteAllBytes($runtimePath,[Text.Encoding]::ASCII.GetBytes('dylib:macos'))
    $withoutManifest=& $tool -Action Status -TargetRoot $targetRoot | ConvertFrom-Json -AsHashtable
    if($withoutManifest.installed -ne $false -or !$withoutManifest.manifestRequired){throw 'Libraries without a release manifest were trusted'}
    $wangRoot=Join-Path (Split-Path $root) 'wang'
    $wang=Get-Wang
    $tagCommit=$sourcePin.Commit
    $libRows=@(foreach($triple in $triples){
        $path=Join-Path $targetRoot "$triple/release/libwang_embed.a"
        [ordered]@{triple=$triple;path="$triple/release/libwang_embed.a";bytes=(Get-Item $path).Length
            sha256=(Get-FileHash $path -Algorithm SHA256).Hash.ToLowerInvariant()}
    })
    $abiHeader=Join-Path $root 'tools/ios/WangEmbed.h'
    $manifest=[ordered]@{format='be.apple-embed-release/1';wangVersion=$sourcePin.Version;wangTag=$sourcePin.Label;tagCommit=$tagCommit
        abiVersion=2;headerSha256=(Get-FileHash $abiHeader -Algorithm SHA256).Hash.ToLowerInvariant()
        macosRuntime=[ordered]@{path='aarch64-apple-darwin/release/libwang_embed.dylib';bytes=(Get-Item $runtimePath).Length
            sha256=(Get-FileHash $runtimePath -Algorithm SHA256).Hash.ToLowerInvariant()}
        compiler=[ordered]@{path=$wang;version=$sourcePin.Version;sha256=(Get-FileHash $wang -Algorithm SHA256).Hash.ToLowerInvariant()};targets=$libRows}
    [IO.File]::WriteAllText((Join-Path $targetRoot 'be-embed-release.json'),($manifest|ConvertTo-Json -Depth 6 -Compress),[Text.UTF8Encoding]::new($false))
    $complete=& $tool -Action Status -TargetRoot $targetRoot | ConvertFrom-Json -AsHashtable
    if($complete.installed -ne $true -or @($complete.targets | Where-Object {!$_.present -or $_.bytes -le 0 -or !$_.sha256}).Count){
        throw "Complete status did not report all libraries: $($complete|ConvertTo-Json -Depth 6 -Compress)"
    }
    $manifest.compiler.sha256='0'*64
    [IO.File]::WriteAllText((Join-Path $targetRoot 'be-embed-release.json'),($manifest|ConvertTo-Json -Depth 6 -Compress),[Text.UTF8Encoding]::new($false))
    $badCompiler=& $tool -Action Status -TargetRoot $targetRoot | ConvertFrom-Json -AsHashtable
    if($badCompiler.installed -ne $false -or $badCompiler.compilerValid -ne $false){throw 'Mismatched compiler hash was trusted'}
    [ordered]@{ok=$true;targets=$triples.Count;planOffline=$true;statusOffline=$true;builds=$false}|ConvertTo-Json -Compress
}finally{
    if(Test-Path -LiteralPath $work){Remove-Item -LiteralPath $work -Recurse -Force}
}
