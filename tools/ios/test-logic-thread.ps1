#requires -Version 7.7
# Run the exported Swift boundary against real WBC without an iOS UI or Metal.
param([string]$WangExe, [switch]$InteropOnly)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
if (!$IsMacOS -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'Arm64') {
    throw 'Requires arm64 macOS and Xcode'
}
. "$PSScriptRoot/../wang.ps1"
$wang = Get-Wang -WangExe $WangExe
$kit = & "$PSScriptRoot/../apple/build-embed.ps1" -Action Status | ConvertFrom-Json -AsHashtable -DateKind String
if (!$kit.manifestValid -or !$kit.headerValid -or !$kit.hashesValid -or $kit.abiVersion -ne 2) {
    throw "Apple Embed validation failed ($($kit.reason))"
}
if (!$kit.installed -and !($InteropOnly -and $kit.reason -ceq 'compiler-hash-mismatch')) {
    throw "Apple Embed provenance check failed ($($kit.reason))"
}
if ($InteropOnly) {
    Write-Warning "Testing WBC interoperability only. Apple export toolchain status = $($kit.reason)"
} elseif ((Get-FileHash -LiteralPath $wang -Algorithm SHA256).Hash -ine $kit.compiler.sha256) {
    throw 'Selected compiler does not match the Apple Embed manifest'
}
$libs = @($kit.targets | Where-Object triple -ceq 'aarch64-apple-darwin')
if ($libs.Count -ne 1) { throw 'Missing arm64 macOS Apple Embed archive' }
$embed = $libs[0].library
$temp = [IO.Directory]::CreateTempSubdirectory('be-ios-logic-').FullName
try {
    $fixture = "$PSScriptRoot/tests/logic"
    function Build-LogicFixture([string]$Source) {
        Set-Content -LiteralPath "$temp/gameplay.wang" -Value $Source -Encoding utf8NoBOM
        Invoke-BeProcess $wang @("build-lib", "$temp/gameplay.wang", "-o", "$temp/gameplay.wanglib", "--target", "ios") 90
        $pack = Get-Content -LiteralPath "$temp/gameplay.pack.json" -Raw | ConvertFrom-Json
        if (!$pack.execution.wbc_complete -or !$pack.execution.apple_pure_interpreter_required) {
            throw 'Expected complete Apple interpreter fixture'
        }
    }
    $source = Get-Content -LiteralPath "$fixture/Gameplay.wang" -Raw
    $clock = [IO.File]::ReadAllText("$PSScriptRoot/../../src/PlayerClock.wang").Substring('@Version("1")'.Length)
    $source += "`n$clock`npub fn project_light(session:Session)->int64 { return 1193046; }`n"
    Build-LogicFixture $source
    $export = Get-Content -LiteralPath "$PSScriptRoot/../pack-ios.ps1" -Raw
    $bridge = [regex]::Match($export,'(?ms)^#include "WangEmbed.h".*?^\s*int64_t next,.*?;')
    if (!$bridge.Success) { throw 'Missing Swift export bridge declarations' }
    Set-Content -LiteralPath "$temp/Bridge.h" -Value $bridge.Value -Encoding utf8NoBOM
    & xcrun --sdk macosx swiftc -parse-as-library -swift-version 5 -O -D BE_LOGIC_PROBE `
        -Xcc "-I$PSScriptRoot" -Xcc "-I$PSScriptRoot/.." -import-objc-header "$temp/Bridge.h" `
        "$PSScriptRoot/GameLogger.swift" "$PSScriptRoot/WangGame.swift" "$PSScriptRoot/Bem3.swift" "$PSScriptRoot/MetalSubmission.swift" `
        "$fixture/LogicThreadProbe.swift" `
        $embed -lresolv -framework Security -framework SystemConfiguration -o "$temp/LogicThreadProbe"
    Invoke-BeProcess "$temp/LogicThreadProbe" @() 30
    # Older projects omit the optional layout and text wrappers.
    $legacy = $source.Substring(0, $source.IndexOf('pub fn project_texts(')).Replace('return 2;', 'return 1;')
    Build-LogicFixture $legacy
    Invoke-BeProcess "$temp/LogicThreadProbe" @("--legacy") 30
    Build-LogicFixture ($source.Replace('return 2;', 'return 3;'))
    Invoke-BeProcess "$temp/LogicThreadProbe" @("--invalid") 30
    [IO.File]::WriteAllBytes("$temp/gameplay.wanglib", [byte[]](1, 2, 3))
    Invoke-BeProcess "$temp/LogicThreadProbe" @("--invalid") 30
} finally {
    [IO.Directory]::Delete($temp, $true)
}
