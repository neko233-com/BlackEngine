#requires -Version 7.7
# Headless compile gate for the Android Wang Embed JNI/GLES native library.
[CmdletBinding()]
param([string]$Root=(Split-Path -Parent (Split-Path -Parent $PSScriptRoot)))
$ErrorActionPreference='Stop'
$Root=[IO.Path]::GetFullPath($Root)
$toolchain=& "$PSScriptRoot/ensure-toolchain.ps1" -Action status -Root $Root|ConvertFrom-Json -AsHashtable -DateKind String
$embed=& "$PSScriptRoot/build-embed.ps1" -Action status -Root $Root|ConvertFrom-Json -AsHashtable -DateKind String
if(!$toolchain.installed){throw "Managed Android toolchain is incomplete: $($toolchain.missing -join ', ')"}
if(!$embed.verified -or $embed.libraries.Count -ne 2){throw 'Run be android embed build before native bridge compile'}
$header=Get-Content -LiteralPath (Join-Path $Root 'tools/ios/WangEmbed.h') -Raw
if($header -notmatch '#define\s+WANG_EMBED_ABI_VERSION\s+2'){throw 'Native hosts require Wang Embed ABI 2'}
$sourcePath=Join-Path $Root 'tools/android/emit-player-embed.ps1'
$source=Get-Content -LiteralPath $sourcePath -Raw
foreach($token in 'wang_embed_init','wang_embed_load_bytecode','gameplay","frame','gameplay","sprites','project_vfx_draw'){
    if(!$source.Contains($token)){throw "Native Embed bridge is missing ABI surface: $token"}
}
if($source -match 'fn_m0__|Android\.WebView|android/webkit/WebView'){throw 'Native Embed bridge retained a retired AOT/WebView path'}
$work=Join-Path $Root "build/android-native-bridge/$([guid]::NewGuid().ToString('N'))"
[void][IO.Directory]::CreateDirectory($work)
try{
    $cpp=Join-Path $work 'android-player.cpp'
    & $sourcePath -OutFile $cpp
    if(!(Test-Path -LiteralPath $cpp -PathType Leaf)){throw 'JNI adapter source was not emitted'}
    $ndk=Join-Path $toolchain.sdkRoot 'ndk/27.2.12479018'
    $prebuilt=Get-ChildItem -LiteralPath (Join-Path $ndk 'toolchains/llvm/prebuilt') -Directory|Select-Object -First 1
    if(!$prebuilt){throw 'Pinned NDK host toolchain is missing'}
    $suffix=if($IsWindows){'.exe'}else{''}
    $clang=Join-Path $prebuilt.FullName "bin/clang++$suffix"
    $success=[Collections.Generic.List[object]]::new()
    foreach($library in $embed.libraries){
        $folder=Join-Path $work $library.abi
        [void][IO.Directory]::CreateDirectory($folder)
        Copy-Item -LiteralPath $library.libraryPath -Destination (Join-Path $folder 'libwang_embed.so')
        $output=Join-Path $folder 'libblackengine.so'
        $args=@("--target=$($library.target)26",'-std=c++17','-Os','-DNDEBUG','-fPIC','-shared','-static-libstdc++',
            '-fvisibility=hidden','-ffunction-sections','-fdata-sections',"-I$(Join-Path $Root 'tools/ios')","-L$folder",
            "-Wl,-rpath-link,$folder",'-Wl,--gc-sections,--exclude-libs,ALL,-z,defs,-z,relro,-z,now,-z,max-page-size=16384',
            '-Wl,-soname,libblackengine.so','-s',$cpp,'-lwang_embed','-llog','-o',$output)
        $compile=& $clang @args 2>&1
        if($LASTEXITCODE){throw "Android JNI compile failed for $($library.abi): $($compile -join ' ')"}
        $readelf=Join-Path $prebuilt.FullName "bin/llvm-readelf$suffix"
        $headers=& $readelf '-W' '-l' $output 2>&1
        if($LASTEXITCODE){throw "Cannot read Android JNI ELF for $($library.abi)"}
        $loads=@($headers|Where-Object {$_ -match '^\s*LOAD\s+'})
        if($loads.Count -lt 3){throw "Android JNI ELF has no LOAD segments: $($library.abi)"}
        foreach($line in $loads){
            $parts=@(([string]$line).Trim() -split '\s+')
            $align=[Convert]::ToInt64($parts[$parts.Count-1].Substring(2),16)
            if($align -lt 16384){throw "Android JNI ELF is not 16 KB aligned: $($library.abi) $line"}
        }
        $success.Add([ordered]@{abi=$library.abi;bytes=(Get-Item -LiteralPath $output).Length;sha256=(Get-FileHash -LiteralPath $output -Algorithm SHA256).Hash.ToLowerInvariant()})
    }
    [ordered]@{ok=$true;abis=@($success);wangEmbed=@($embed.libraries|ForEach-Object {[ordered]@{abi=$_.abi;sha256=$_.librarySha256;bytes=$_.libraryBytes}})
        pageAlignmentBytes=16384;emulator=$false;systemJdk=$false}|ConvertTo-Json -Compress -Depth 5
}finally{
    if(Test-Path -LiteralPath $work){Remove-Item -LiteralPath $work -Recurse -Force}
}
