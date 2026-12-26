#requires -Version 7.7
# Offline contract checks for the Android wang-embed toolchain wrapper.
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$builder=Join-Path $PSScriptRoot 'build-embed.ps1'
$run=Join-Path $root "build/android-embed-toolchain-test/$([guid]::NewGuid().ToString('N'))"
function Assert([bool]$condition,[string]$message){if(!$condition){throw $message}}
try{
    if(!(Test-Path -LiteralPath $builder -PathType Leaf)){throw 'Missing managed wang-embed build wrapper'}
    foreach($hostPlatform in 'windows-x64','macos-arm64','macos-x64','linux-x64'){
        $raw=& $builder -Action plan -Root $run -HostPlatform $hostPlatform
        $plan=$raw|ConvertFrom-Json -AsHashtable -DateKind String
        Assert ($plan.format -ceq 'be.android-embed/1') "Unexpected embed plan format for $hostPlatform"
        Assert ($plan.action -ceq 'plan' -and $plan.host -ceq $hostPlatform) "Wrong embed plan host for $hostPlatform"
        Assert ($plan.target -ceq 'aarch64-linux-android') 'Wrong Wang Embed Android target'
        Assert ($plan.ndkVersion -ceq '27.2.12479018') 'The Android Embed build must pin NDK 27.2.12479018'
        Assert ($plan.cargoCommand -ceq 'cargo build --locked --release -p wang-embed --target aarch64-linux-android') 'Unexpected Cargo build command'
        Assert ($plan.environment -contains 'CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER') 'Android Cargo linker is missing from the plan'
        Assert ($plan.environment -contains 'CC_aarch64_linux_android' -and $plan.environment -contains 'AR_aarch64_linux_android') 'NDK CC/AR variables are missing from the plan'
        Assert ($plan.libraryPath -match '[\\/]target[\\/]aarch64-linux-android[\\/]release[\\/]libwang_embed\.so$') 'Wrong libwang_embed output path'
        Assert ($plan.emulator -eq $false -and $plan.systemJdk -eq $false) 'Embed build plan must exclude QEMU and system JDK'
        Assert ($plan.wangCompilerSha256 -match '^[0-9a-f]{64}$') 'Plan is missing the resolved Wang Release SHA-256'
    }
    $statusRaw=& $builder -Action status -Root $run -HostPlatform macos-arm64
    $status=$statusRaw|ConvertFrom-Json -AsHashtable -DateKind String
    Assert ($status.action -ceq 'status' -and $status.host -ceq 'macos-arm64') 'Wrong embed status response'
    Assert ($status.toolchainInstalled -eq $false -and $status.toolchainMissing.Count -gt 0) 'Status should inspect the empty local module root without installing it'
    Assert ($status.verified -eq $false) 'An empty test root must report no verified Embed manifest'
    Assert ($status.libraryPath -match '[\\/]target[\\/]aarch64-linux-android[\\/]release[\\/]libwang_embed\.so$') 'Status reported the wrong library path'
    Assert (!(Test-Path -LiteralPath (Join-Path $run '.env_local/android/toolchain'))) 'Plan/status unexpectedly installed Android modules'
    [ordered]@{ok=$true;hosts=4;target='aarch64-linux-android';ndk='27.2.12479018';noBuild=$true;noNetwork=$true;noEmulator=$true;systemJdk=$false}|ConvertTo-Json -Compress
}finally{
    if(Test-Path -LiteralPath $run){Remove-Item -LiteralPath $run -Recurse -Force}
}
