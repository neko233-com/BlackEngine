#requires -Version 7.5
# Headless BEM3 parity gate across Wang VM/native, native Java, native Swift,
# and Windows C++ PE32+ under Kiri Wine.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Push-Location $root
try {
    $wang = @(pwsh -NoProfile -File ./tools/test-scene-format.ps1 2>&1) -join "`n"
    if ($LASTEXITCODE -ne 0 -or $wang -notmatch '"ok":true') { throw "Wang BEM3 gate failed: $wang" }

    $jdir = Join-Path ([IO.Path]::GetTempPath()) ('be-bem3-java-' + [guid]::NewGuid().ToString('N'))
    [void][IO.Directory]::CreateDirectory($jdir)
    $jbuild = @(javac -d $jdir tools/android/UpdateManifest.java tools/android/PlayerBehavior.java tools/android/tests/Bem3LoaderTest.java 2>&1) -join "`n"
    if ($LASTEXITCODE -ne 0) { throw "Java compile failed: $jbuild" }
    $java = @(java -cp $jdir com.blackengine.player.Bem3LoaderTest build/bem3/behavior-be2.bemesh build/bem3/behavior.bemesh 2>&1) -join "`n"
    if ($LASTEXITCODE -ne 0 -or $java -notmatch 'java-bem3-ok') { throw "Java BEM3 failed: $java" }

    $swift = Join-Path ([IO.Path]::GetTempPath()) ('be-bem3-swift-' + [guid]::NewGuid().ToString('N'))
    $sbuild = @(swiftc -O tools/ios/Bem3.swift tools/ios/tests/bem3/main.swift -o $swift 2>&1) -join "`n"
    if ($LASTEXITCODE -ne 0) { throw "Swift compile failed: $sbuild" }
    $sr = @(& $swift build/bem3/behavior-be2.bemesh build/bem3/behavior.bemesh 2>&1) -join "`n"
    if ($LASTEXITCODE -ne 0 -or $sr -notmatch 'swift-bem3-ok') { throw "Swift BEM3 failed: $sr" }

    $null = & "$PSScriptRoot/windows/emit-bem3-loader.ps1" -Out 'build/cross-windows/bem3-loader.cpp'
    $cpp = @(docker --context kiri run --rm --platform linux/amd64 -w /work `
        --mount "type=bind,source=$root,target=/work" blackengine-kiri-windows:local `
        sh -lc 'mkdir -p build/cross-windows/bem3-loader && x86_64-w64-mingw32-g++ -std=c++17 -O2 -static-libgcc -static-libstdc++ build/cross-windows/bem3-loader.cpp -o build/cross-windows/bem3-loader/blackengine.exe && WINEDEBUG=-all WINEPREFIX=/tmp/wine WINEARCH=win64 wine64-stable /work/build/cross-windows/bem3-loader/blackengine.exe build/bem3/behavior-be2.bemesh build/bem3/behavior.bemesh' 2>&1) -join "`n"
    if ($LASTEXITCODE -ne 0 -or $cpp -notmatch 'cpp-bem3-ok') { throw "Windows C++ BEM3 failed: $cpp" }

    [ordered]@{ ok = $true; wang = '3/3 VM+native+web'; java = ($java -split "`n")[-1];
        swift = ($sr -split "`n")[-1]; windowsKiri = ($cpp -split "`n")[-1] } | ConvertTo-Json -Compress
} finally {
    if ($jdir -and (Test-Path -LiteralPath $jdir)) { Remove-Item -LiteralPath $jdir -Recurse -Force }
    if ($swift -and (Test-Path -LiteralPath $swift)) { Remove-Item -LiteralPath $swift -Force }
    Pop-Location
}
