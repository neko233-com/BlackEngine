#requires -Version 7.5
# Production SDK + simulator acceptance gate on macOS:
# Xcode metal CLI (MSL), glslang + spirv-val (GLSL 450/SPIR-V), locally built
# DXC (HLSL 6/DXIL), iOS Simulator Swift BEM3, Android emulator C++ BEM3.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
. "$PSScriptRoot/wang.ps1"
$compiler=Get-Wang
Push-Location $root
try {
    $dev = '/Applications/Xcode.app/Contents/Developer'
    if (!(Test-Path -LiteralPath $dev -PathType Container)) { throw 'Xcode.app not found' }
    $env:DEVELOPER_DIR = $dev
    $out = 'build/native-kernels'
    if (Test-Path -LiteralPath $out) { Remove-Item -LiteralPath $out -Recurse -Force }
    $null = & $compiler run src/tools/NativeGpuKernelTool.wang -- $out 2>&1
    $metal = xcrun -sdk macosx metal --version 2>&1 | Select-Object -First 1
    $msl = 0
    foreach ($f in @(Get-ChildItem -LiteralPath $out -Filter '*_msl.*' | Where-Object { $_.Extension -eq '.metal' })) {
        $air = [IO.Path]::ChangeExtension($f.FullName, '.air')
        $err = & xcrun -sdk macosx metal -c $f.FullName -o $air 2>&1
        if ($LASTEXITCODE -ne 0) { throw "MSL compile failed $($f.Name): $($err -join ' ')" }
        $msl++
    }
    $airList = @(Get-ChildItem -LiteralPath $out -Filter '*_msl.air' | ForEach-Object FullName)
    $lib = Join-Path $out 'be-native-kernels.metallib'
    $null = & xcrun -sdk macosx metallib -o $lib @airList 2>&1
    if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $lib -PathType Leaf)) { throw 'metallib link failed' }

    $spv = 0
    foreach ($f in @(Get-ChildItem -LiteralPath $out -Filter '*_glsl450.*' | Where-Object { $_.Extension -in '.frag','.comp' })) {
        $stage = if ($f.Name -like 'compute_gi*') { 'comp' } else { 'frag' }
        $spvFile = [IO.Path]::ChangeExtension($f.FullName, '.spv')
        $err = & glslangValidator -S $stage -V $f.FullName -o $spvFile 2>&1
        if ($LASTEXITCODE -ne 0) { throw "GLSL compile failed $($f.Name): $($err -join ' ')" }
        $err = & spirv-val $spvFile 2>&1
        if ($LASTEXITCODE -ne 0) { throw "SPIR-V validation failed $($f.Name): $($err -join ' ')" }
        $spv++
    }

    $dxc = Join-Path ([IO.Path]::GetTempPath()) 'opencode/dxc-build/bin/dxc'
    $dxil = 0
    if (Test-Path -LiteralPath $dxc -PathType Leaf) {
        foreach ($f in @(Get-ChildItem -LiteralPath $out -Filter '*_hlsl6.*' | Where-Object { $_.Extension -in '.hlsl','.comp' })) {
            $stage = 'ps_6_6'; $entry = 'be_vsm_sample'
            if ($f.Name -like 'compute_gi*') { $stage = 'cs_6_6'; $entry = 'be_gi_probe' }
            elseif ($f.Name -like 'visibility_resolve*') { $entry = 'be_vb_resolve' }
            $dst = [IO.Path]::ChangeExtension($f.FullName, '.dxil')
            $err = & $dxc -T $stage -E $entry $f.FullName -Fo $dst 2>&1
            if ($LASTEXITCODE -ne 0) { throw "HLSL DXIL failed $($f.Name): $($err -join ' ')" }
            $spvFromHlsl = [IO.Path]::ChangeExtension($f.FullName, '.dxc.spv')
            $err = & $dxc -T $stage -E $entry -spirv $f.FullName -Fo $spvFromHlsl 2>&1
            if ($LASTEXITCODE -ne 0) { throw "HLSL SPIR-V failed $($f.Name): $($err -join ' ')" }
            $err = & spirv-val $spvFromHlsl 2>&1
            if ($LASTEXITCODE -ne 0) { throw "HLSL SPIR-V validation failed $($f.Name): $($err -join ' ')" }
            $dxil++
        }
    }

    $swiftBin = Join-Path ([IO.Path]::GetTempPath()) 'be-ios-sim-bem3'
    $sdk = & xcrun --sdk iphonesimulator --show-sdk-path 2>&1 | Select-Object -Last 1
    $serr = & swiftc -target arm64-apple-ios18.0-simulator -sdk $sdk -O `
        tools/ios/Bem3.swift tools/ios/tests/bem3/main.swift -o $swiftBin 2>&1
    if ($LASTEXITCODE -ne 0) { throw "iOS Swift compile failed: $($serr -join ' ')" }
    $ios = @(& xcrun simctl spawn booted $swiftBin `
        "$root/build/bem3/behavior-be2.bemesh" "$root/build/bem3/behavior.bemesh" 2>&1) -join "`n"
    if ($LASTEXITCODE -ne 0 -or $ios -notmatch 'swift-bem3-ok') { throw "iOS Simulator failed: $ios" }

    $adb = "$HOME/Library/Android/sdk/platform-tools/adb"
    $ndk = "$HOME/Library/Android/sdk/ndk/23.2.8568313/toolchains/llvm/prebuilt/darwin-x86_64/bin/aarch64-linux-android23-clang++"
    if (!(Test-Path -LiteralPath $adb -PathType Leaf) -or !(Test-Path -LiteralPath $ndk -PathType Leaf)) {
        throw 'Android SDK/NDK missing'
    }
    $blue = & "$PSScriptRoot/android/bluestacks-device.ps1" | ConvertFrom-Json
    if (!$blue.ok) { throw 'BlueStacks Air device unavailable' }
    $serial = $blue.device
    $null = & "$PSScriptRoot/windows/emit-bem3-loader.ps1" -Out 'build/cross-windows/bem3-loader-android.cpp' -Posix
    $androidBin = Join-Path ([IO.Path]::GetTempPath()) 'be-android-bem3'
    $aerr = & $ndk -std=c++17 -O2 -static-libstdc++ 'build/cross-windows/bem3-loader-android.cpp' -o $androidBin 2>&1
    if ($LASTEXITCODE -ne 0) { throw "Android NDK compile failed: $($aerr -join ' ')" }
    $null = & $adb -s $serial shell mkdir -p /data/local/tmp/be-bem3 2>&1
    $null = & $adb -s $serial push $androidBin /data/local/tmp/be-bem3/bem3 2>&1
    $null = & $adb -s $serial push "$root/build/bem3/behavior-be2.bemesh" /data/local/tmp/be-bem3/be2.bemesh 2>&1
    $null = & $adb -s $serial push "$root/build/bem3/behavior.bemesh" /data/local/tmp/be-bem3/bem3.bemesh 2>&1
    $android = @(& $adb -s $serial shell /data/local/tmp/be-bem3/bem3 /data/local/tmp/be-bem3/be2.bemesh /data/local/tmp/be-bem3/bem3.bemesh 2>&1) -join "`n"
    if ($LASTEXITCODE -ne 0 -or $android -notmatch 'cpp-bem3-ok') { throw "BlueStacks Air failed: $android" }

    $metalRt = & "$PSScriptRoot/ios/test-metal-rt.ps1" | ConvertFrom-Json
    if (!$metalRt.ok) { throw 'Native Metal BLAS/TLAS driver probe failed' }
    [ordered]@{ ok = $true; metal = $metal; mslCompiled = $msl; metallibBytes = (Get-Item $lib).Length;
        glslSpirvValidated = $spv; hlsl6DxilCompiled = $dxil; metalRt = $metalRt;
        iosSimulator = ($ios -split "`n")[-1]; androidBluestacks = ($android -split "`n")[-1];
        bluestacks = $blue.device } | ConvertTo-Json -Compress
} finally {
    Pop-Location
}
