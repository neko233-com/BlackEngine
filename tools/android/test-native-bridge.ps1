#requires -Version 7.7
# Headless compile gate for the Android Wang Embed JNI/Vulkan native libraries.
[CmdletBinding()]
param([string]$Root=(Split-Path -Parent (Split-Path -Parent $PSScriptRoot)))
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$Root=[IO.Path]::GetFullPath($Root)
. (Join-Path $Root 'scripts/guard.ps1')
$toolchain=& "$PSScriptRoot/ensure-toolchain.ps1" -Action status -Root $Root|ConvertFrom-Json -AsHashtable -DateKind String
$embed=& "$PSScriptRoot/build-embed.ps1" -Action status -Root $Root|ConvertFrom-Json -AsHashtable -DateKind String
if(!$toolchain.installed){throw "Managed Android toolchain is incomplete: $($toolchain.missing -join ', ')"}
if(!$embed.verified -or @($embed.libraries).Count -ne 2){throw 'Android Embed libraries are not verified against the current Wang Release tag'}
$header=Get-Content -LiteralPath (Join-Path $Root 'tools/ios/WangEmbed.h') -Raw
if($header -notmatch '#define\s+WANG_EMBED_ABI_VERSION\s+2'){throw 'Native hosts require Wang Embed ABI 2'}
$sourcePath=Join-Path $PSScriptRoot 'emit-player-embed.ps1'
$source=Get-Content -LiteralPath $sourcePath -Raw
foreach($token in 'wang_embed_init','wang_embed_load_bytecode','project_frame_api','project_create','project_speed','project_frame','project_sprites'){
    if(!$source.Contains($token)){throw "Native Embed bridge is missing entry-root ABI surface: $token"}
}
if($source -match 'fn_m0__|Call\([^\r\n]*"gameplay"|Android\.WebView|android/webkit/WebView'){
    throw 'Native Embed bridge retained a retired AOT, raw gameplay-module or WebView path'
}

$work=Join-Path $Root "build/android-native-bridge/$([guid]::NewGuid().ToString('N'))"
[void][IO.Directory]::CreateDirectory($work)
function Test-RegularFile([string]$Path){
    if(!(Test-Path -LiteralPath $Path -PathType Leaf)){return $false}
    $item=Get-Item -LiteralPath $Path -Force
    return $item -is [IO.FileInfo] -and !$item.LinkType -and !($item.Attributes -band [IO.FileAttributes]::ReparsePoint)
}
function Resolve-ManagedNdkFile([string]$Path,[string]$NdkRoot){
    $item=Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    if(!$item){throw "Managed NDK tool is missing: $Path"}
    if($item.LinkType -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)){
        $resolved=$item.ResolveLinkTarget($true)
        if(!$resolved){throw "Cannot resolve NDK tool link: $Path"}
        $full=[IO.Path]::GetFullPath($resolved.FullName)
    }else{$full=[IO.Path]::GetFullPath($item.FullName)}
    $base=[IO.Path]::GetFullPath((Resolve-Path -LiteralPath $NdkRoot).Path).TrimEnd([IO.Path]::DirectorySeparatorChar,[IO.Path]::AltDirectorySeparatorChar)
    $relative=[IO.Path]::GetRelativePath($base,$full)
    if([IO.Path]::IsPathRooted($relative) -or $relative -ceq '..' -or
       $relative.StartsWith('..'+[IO.Path]::DirectorySeparatorChar,[StringComparison]::Ordinal) -or
       $relative.StartsWith('..'+[IO.Path]::AltDirectorySeparatorChar,[StringComparison]::Ordinal)){
        throw 'Managed NDK tool link escaped the pinned NDK'
    }
    if(!(Test-RegularFile $full)){throw "NDK tool does not resolve to a regular file: $Path"}
    return $full
}
try{
    $cpp=Join-Path $work 'android-player.cpp'
    & $sourcePath -OutFile $cpp
    if(!(Test-RegularFile $cpp)){throw 'JNI adapter source was not emitted'}
    $ndk=Join-Path $toolchain.sdkRoot 'ndk/27.2.12479018'
    $prebuiltRoot=Join-Path $ndk 'toolchains/llvm/prebuilt'
    $prebuilt=Get-ChildItem -LiteralPath $prebuiltRoot -Directory -ErrorAction Stop|Select-Object -First 1
    if(!$prebuilt){throw 'Pinned NDK host toolchain is missing'}
    $suffix=if($IsWindows){'.exe'}else{''}
    $clang=Join-Path $prebuilt.FullName "bin/clang++$suffix"
    $null=Resolve-ManagedNdkFile $clang $ndk
    $readelf=Join-Path $prebuilt.FullName "bin/llvm-readelf$suffix"
    $null=Resolve-ManagedNdkFile $readelf $ndk
    $success=[Collections.Generic.List[object]]::new()
    foreach($library in $embed.libraries){
        $folder=Join-Path $work $library.abi
        [void][IO.Directory]::CreateDirectory($folder)
        Copy-Item -LiteralPath $library.libraryPath -Destination (Join-Path $folder 'libwang_embed.so')
        $output=Join-Path $folder 'libblackengine.so'
        $args=@("--target=$($library.target)26",'-std=c++17','-Os','-DNDEBUG','-fPIC','-shared','-static-libstdc++',
            '-fvisibility=hidden','-ffunction-sections','-fdata-sections',"-I$(Join-Path $Root 'tools/ios')","-L$folder",
            "-Wl,-rpath-link,$folder",'-Wl,--gc-sections,--exclude-libs,ALL,-z,defs,-z,relro,-z,now,-z,max-page-size=16384',
            '-Wl,-soname,libblackengine.so','-s',$cpp,"$PSScriptRoot/Vulkan.cpp",'-lwang_embed','-lvulkan','-landroid','-llog','-o',$output)
        $compileLog=Join-Path $work "$($library.abi)-clang.stderr.log"
        try{Invoke-BeProcess -FilePath $clang -ArgumentList $args -TimeoutSeconds 180 -MinFreeMiB 512 -ErrorFile $compileLog|Out-Null}
        catch{
            $tail=if(Test-Path -LiteralPath $compileLog){(Get-Content -LiteralPath $compileLog -Tail 48) -join [char]10}else{''}
            throw "Android JNI compile failed for $($library.abi): $($_.Exception.Message)`n$tail"
        }
        if(!(Test-RegularFile $output)){throw "NDK clang did not publish the JNI library for $($library.abi)"}
        $exports=Invoke-BeProcess -FilePath $readelf -ArgumentList @('-W','--dyn-syms',$output) -TimeoutSeconds 30 -MinFreeMiB 512
        foreach ($method in 'open','name','close','mesh','texture','release','begin','particles','post','read','end') {
            if (!(($exports -join "`n") -cmatch "GLOBAL\s+DEFAULT\s+\d+\s+Java_com_blackengine_player_Vulkan_$method\b")) {
                throw "Missing Vulkan JNI export $method for $($library.abi)"
            }
        }
        $lines=@(Invoke-BeProcess -FilePath $readelf -ArgumentList @('-W','-l',$output) -TimeoutSeconds 30 -MinFreeMiB 512)
        $loadLines=@(($lines -join [char]10) -split '\r?\n'|Where-Object {$_ -match '^\s*LOAD\s+'})
        if(!$loadLines.Count){throw "Android JNI ELF has no readable LOAD segments: $($library.abi)"}
        $alignments=[Collections.Generic.List[int64]]::new()
        foreach($line in $loadLines){
            $parts=@(([string]$line).Trim() -split '\s+')
            $align=[Convert]::ToInt64($parts[$parts.Count-1].Substring(2),16)
            if($align -lt 16384 -or ($align%16384) -ne 0){throw "Android JNI ELF is not 16 KB aligned: $($library.abi) $line"}
            $alignments.Add($align)
        }
        $success.Add([ordered]@{abi=$library.abi;bytes=(Get-Item -LiteralPath $output).Length
            sha256=(Get-FileHash -LiteralPath $output -Algorithm SHA256).Hash.ToLowerInvariant()
            loadSegments=$alignments.Count;minimumLoadAlignment=(($alignments|Measure-Object -Minimum).Minimum)})
    }
    [ordered]@{ok=$true;format='be.android-native-bridge/1';abis=@($success)
        wangEmbed=@($embed.libraries|ForEach-Object {[ordered]@{abi=$_.abi;target=$_.target;librarySha256=$_.librarySha256;libraryBytes=$_.libraryBytes}})
        wangReleaseTag=$embed.wangReleaseTag;wangReleaseCommit=$embed.wangReleaseCommit;pageAlignmentBytes=16384
        emulator=$false;systemJdk=$false}|ConvertTo-Json -Compress -Depth 8
}finally{
    if(Test-Path -LiteralPath $work){Remove-Item -LiteralPath $work -Recurse -Force}
}
