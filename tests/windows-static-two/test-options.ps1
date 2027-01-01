# Static two-texture mode is preview-only; unsupported combinations must fail
# before invoking the compiler, network, or any Player process.
#requires -Version 7.5
$ErrorActionPreference='Stop'; $PSNativeCommandUseErrorActionPreference=$false
$engine=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$script=Join-Path $engine 'tools/windows/build.ps1'
$pwsh=(Get-Process -Id $PID).Path
function Reject([string[]]$Arguments,[string]$Expected) {
    $output=@(& $pwsh -NoProfile -File $script @Arguments 2>&1 | Out-String) -join ''
    if($LASTEXITCODE -eq 0 -or $output -notmatch [regex]::Escape($Expected)){throw "Unsupported option was not rejected: $output"}
    "PASS $Expected"
}
Reject @('-StaticTwoTextures') 'experimental plain 3D preview only'
$base=@('-Game','-Project','missing-test-project','-Entry','missing-test.wang',
    '-BaseScene','missing-test.bemesh','-BaseTexture','missing-test.bts','-StaticTwoTextures')
Reject $base 'experimental plain 3D preview only'
Reject ($base+@('-PreviewOnly','-Sprites')) 'experimental plain 3D preview only'
Reject ($base+@('-PreviewOnly','-SignedCodeUrl','https://invalid.invalid')) 'does not support signed-code channels'
Reject ($base+@('-PreviewOnly','-PresentationUrl','https://invalid.invalid')) 'does not support presentation channels'
# The combinations must reach the existing verified-module requirement. This
# checks option routing only; it does not bypass or prove qualification.
foreach($extra in @(@('-Msaa4'),@('-AdaptiveDisplay'),@('-Msaa4','-AdaptiveDisplay'))) {
    $output=@(& $pwsh -NoProfile -File $script @($base+@('-PreviewOnly')+$extra) 2>&1 | Out-String) -join ''
    if($LASTEXITCODE -eq 0 -or $output -notmatch 'requires a verified module directory') {throw "Combination did not reach existing module gate: $output"}
    "PASS combination reaches existing module gate: $($extra -join ' ')"
}
