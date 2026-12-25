#requires -Version 7.5
# M3 headless gate: native BEM3 loaders (Wang/Java/Swift/Windows C++),
# native GPU kernel emitters (MSL/GLSL450/HLSL6), and Kiri Windows PE32+ Wine.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Push-Location $root
try {
    . ./scripts/guard.ps1
    $wang = Get-Wang
    $bem3 = @(pwsh -NoProfile -File ./tools/test-bem3-native.ps1 2>&1) -join "`n"
    if ($LASTEXITCODE -ne 0 -or $bem3 -notmatch '"ok":true') { throw "BEM3 native gate failed: $bem3" }
    $vm = @(& $wang test tests/NativeGpuKernels.test.wang -j 1 2>&1) -join "`n"
    $native = @(& $wang test tests/NativeGpuKernels.test.wang -j 1 --native 2>&1) -join "`n"
    if ($vm -notmatch '1 passed, 0 skipped, 0 failed' -or $native -notmatch 'native: 1 passed, 0 failed') {
        throw "NativeGpuKernels parity failed: $vm / $native"
    }
    $kiri = @(pwsh -NoProfile -File ./tools/cross-windows.ps1 -Entry scripts/kiri/native-gpu-check.wang `
        -OutDir build/cross-windows/native-gpu-check -Run -UseHostWang 2>&1) -join "`n"
    if ($LASTEXITCODE -ne 0 -or $kiri -notmatch 'kiri-native-gpu-ok') { throw "Kiri native GPU check failed: $kiri" }
    [ordered]@{ ok = $true; bem3 = ($bem3 | ConvertFrom-Json); kernels = '1/1 VM+native';
        windowsKiri = ([regex]::Match($kiri, 'kiri-native-gpu-ok[^\r\n]*').Value) } | ConvertTo-Json -Compress -Depth 6
} finally { Pop-Location }
