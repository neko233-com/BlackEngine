#requires -Version 7.5
# Run the exported Swift boundary against real WBC without an iOS UI or Metal.
param([string]$WangExe)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
if (!$IsMacOS -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'Arm64') {
    throw 'Requires arm64 macOS and Xcode'
}
. "$PSScriptRoot/../wang.ps1"
. "$PSScriptRoot/../../scripts/guard.ps1"
$wang = Get-Wang -WangExe $WangExe
$embed = & "$PSScriptRoot/resolve-embed.ps1" -Target macos
$temp = [IO.Directory]::CreateTempSubdirectory('be-ios-logic-').FullName
try {
    $fixture = "$PSScriptRoot/tests/logic"
    Copy-Item -LiteralPath "$fixture/Gameplay.wang" -Destination "$temp/gameplay.wang"
    Invoke-BeProcess $wang @("build-lib", "$temp/gameplay.wang", "-o", "$temp/gameplay.wanglib", "--target", "ios") 90
    $pack = Get-Content -LiteralPath "$temp/gameplay.pack.json" -Raw | ConvertFrom-Json
    if (!$pack.execution.wbc_complete -or !$pack.execution.apple_pure_interpreter_required) {
        throw 'Expected complete Apple interpreter fixture'
    }
    $export = Get-Content -LiteralPath "$PSScriptRoot/../pack-ios.ps1" -Raw
    $bridge = [regex]::Match($export,'(?ms)^#include "WangEmbed.h".*?^\s*int64_t next,.*?;')
    if (!$bridge.Success) { throw 'Missing Swift export bridge declarations' }
    Set-Content -LiteralPath "$temp/Bridge.h" -Value $bridge.Value -Encoding utf8NoBOM
    & xcrun --sdk macosx swiftc -parse-as-library -swift-version 5 -O -D BE_LOGIC_PROBE `
        -Xcc "-I$PSScriptRoot" -import-objc-header "$temp/Bridge.h" `
        "$PSScriptRoot/WangGame.swift" "$PSScriptRoot/Bem3.swift" "$PSScriptRoot/MetalSubmission.swift" `
        "$fixture/LogicThreadProbe.swift" `
        $embed -lresolv -framework Security -framework SystemConfiguration -o "$temp/LogicThreadProbe"
    Invoke-BeProcess "$temp/LogicThreadProbe" @() 30
    [IO.File]::WriteAllBytes("$temp/gameplay.wanglib", [byte[]](1, 2, 3))
    Invoke-BeProcess "$temp/LogicThreadProbe" @("--invalid") 30
} finally {
    [IO.Directory]::Delete($temp, $true)
}
