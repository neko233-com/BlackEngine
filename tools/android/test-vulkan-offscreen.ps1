#requires -Version 7.7
# macOS host check. Replace only Android WSI and asset I/O with a headless
# Vulkan surface and local files. No Activity or Android driver is involved.
param([Parameter(Mandatory)][string]$Ndk,[Parameter(Mandatory)][string]$Jdk,
      [string]$Prefix='/opt/homebrew',[switch]$DynamicPost)
$ErrorActionPreference='Stop'
if(!$IsMacOS){throw 'This offscreen check requires MoltenVK on macOS'}
$src="$PSScriptRoot/tests/offscreen"
$tmp=[IO.Directory]::CreateTempSubdirectory('be-offscreen-').FullName
try {
    foreach($sprite in $true,$false){
        $shaders=& "$PSScriptRoot/compile-vulkan.ps1" -Ndk $Ndk -Sprites:$sprite -Particles -DynamicPost:$DynamicPost -PostVolume @{
            enabled=$true;brightness=12;contrast=256;saturation=256
        }
        foreach($key in $shaders.Keys){[IO.File]::WriteAllBytes("$tmp/$key",$shaders[$key])}
    }
    & xcrun clang++ -std=c++17 "-I$src" "-I$PSScriptRoot" "-I$Jdk/include" "-I$Jdk/include/darwin" `
        "-I$Prefix/include" "-L$Prefix/lib" -lMoltenVK "-Wl,-rpath,$Prefix/lib" '-fsanitize=address,undefined' `
        "-DBE_TEST_DYNAMIC_POST=$([int]$DynamicPost.IsPresent)" "$src/render.cpp" -o "$tmp/render"
    if($LASTEXITCODE){throw 'Vulkan harness compilation failed'}
    Push-Location $tmp
    try {
        & ./render
        if($LASTEXITCODE){throw 'Vulkan offscreen render failed'}
    } finally { Pop-Location }
} finally { [IO.Directory]::Delete($tmp,$true) }
