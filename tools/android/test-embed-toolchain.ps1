#requires -Version 7.7
# Offline contract checks for the Android wang-embed toolchain wrapper.
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$builder=Join-Path $PSScriptRoot 'build-embed.ps1'
$run=Join-Path $root "build/android-embed-toolchain-test/$([guid]::NewGuid().ToString('N'))"
function Assert([bool]$condition,[string]$message){if(!$condition){throw $message}}
. "$root/tools/wang.ps1"
$sourcePin=Get-BeEmbedSource (Join-Path (Split-Path $root) 'wang') (Get-Wang)
try{
    if(!(Test-Path -LiteralPath $builder -PathType Leaf)){throw 'Missing managed wang-embed build wrapper'}
    foreach($hostPlatform in 'windows-x64','macos-arm64','macos-x64','linux-x64'){
        $raw=& $builder -Action plan -Root $run -HostPlatform $hostPlatform
        $plan=$raw|ConvertFrom-Json -AsHashtable -DateKind String
        Assert ($plan.format -ceq 'be.android-embed/1') "Unexpected embed plan format for $hostPlatform"
        Assert ($plan.action -ceq 'plan' -and $plan.host -ceq $hostPlatform) "Wrong embed plan host for $hostPlatform"
        Assert ($plan.wangReleaseTag -ceq $sourcePin.Label -and $plan.wangReleaseCommit -match '^[0-9a-f]{40}$') 'Embed source must match the compiler source pin'
        Assert ($plan.target -ceq 'aarch64-linux-android') 'Wrong primary Wang Embed Android target'
        Assert ($plan.ndkVersion -ceq '27.2.12479018') 'The Android Embed build must pin NDK 27.2.12479018'
        Assert ($plan.cargoCommand -ceq 'cargo build --locked --release -p wang-embed --target aarch64-linux-android') 'Unexpected Cargo build command'
        Assert ($plan.cargoCommands.Count -eq 2) 'Plan must build both Android ABIs'
        Assert ($plan.targets.Count -eq 2 -and $plan.rustTargets.Count -eq 2) 'Plan must describe both Rust Android targets'
        $arm=$plan.targets|Where-Object target -CEQ 'aarch64-linux-android'|Select-Object -First 1
        $x64=$plan.targets|Where-Object target -CEQ 'x86_64-linux-android'|Select-Object -First 1
        Assert ($arm.abi -ceq 'arm64-v8a' -and $x64.abi -ceq 'x86_64') 'Wrong APK/AAB ABI mapping'
        Assert ($arm.libraryPath -match ('[\\/]target[\\/]be-embed-release-'+[regex]::Escape($sourcePin.Version)+'[\\/]aarch64-linux-android[\\/]release[\\/]libwang_embed\.so$')) 'Wrong arm64 libwang_embed output path'
        Assert ($x64.libraryPath -match ('[\\/]target[\\/]be-embed-release-'+[regex]::Escape($sourcePin.Version)+'[\\/]x86_64-linux-android[\\/]release[\\/]libwang_embed\.so$')) 'Wrong x86_64 libwang_embed output path'
        Assert ($plan.libraryPath -ceq $arm.libraryPath -and $plan.librarySha256 -ceq '') 'Legacy plan fields must point to arm64'
        Assert ($plan.rustTargetPolicy -ceq 'add-only-when-missing') 'Rust targets must only be installed when absent'
        Assert ($plan.rustFlags -ceq '-C link-arg=-Wl,-z,max-page-size=16384') 'Missing 16 KB Android page-size link flag'
        Assert ($plan.requiredLoadAlignment -ceq '0x4000' -and $plan.verifyAllLoadSegments -eq $true) 'Plan must verify every PT_LOAD alignment'
        Assert ($plan.readelf -ceq 'managed-ndk-llvm-readelf') 'Program headers must be verified with the managed NDK readelf'
        Assert ($plan.readelfSymlinkPolicy -ceq 'resolve-final-target-under-pinned-ndk') 'NDK readelf symlink must stay inside the managed NDK'
        Assert ($plan.environment -contains 'RUSTFLAGS') 'The page alignment flag must be passed through RUSTFLAGS'
        foreach($name in 'CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER','CARGO_TARGET_X86_64_LINUX_ANDROID_LINKER'){
            Assert ($plan.environment -contains $name) "Android Cargo linker $name is missing from the plan"
        }
        foreach($name in 'CC_aarch64_linux_android','AR_aarch64_linux_android','CC_x86_64_linux_android','AR_x86_64_linux_android'){
            Assert ($plan.environment -contains $name) "NDK CC/AR variable $name is missing from the plan"
        }
        Assert ($plan.emulator -eq $false -and $plan.systemJdk -eq $false) 'Embed build plan must exclude QEMU and system JDK'
        Assert ($plan.wangCompilerSha256 -match '^[0-9a-f]{64}$') 'Plan is missing the resolved Wang Release SHA-256'
        Assert ($plan.wangReleaseCommit -ceq $sourcePin.Commit) 'Plan must pin the exact current Wang source commit'
    }
    $statusRaw=& $builder -Action status -Root $run -HostPlatform macos-arm64
    $status=$statusRaw|ConvertFrom-Json -AsHashtable -DateKind String
    Assert ($status.action -ceq 'status' -and $status.host -ceq 'macos-arm64') 'Wrong embed status response'
    Assert ($status.toolchainInstalled -eq $false -and $status.toolchainMissing.Count -gt 0) 'Status should inspect the empty local module root without installing it'
    Assert ($status.verified -eq $false) 'An empty test root must report no verified Embed manifest'
    Assert ($status.libraries.Count -eq 2) 'Status must report both Android libraries'
    foreach($library in $status.libraries){
        Assert ($library.Contains('abi') -and $library.Contains('target') -and $library.Contains('libraryPath') -and
            $library.Contains('librarySha256') -and $library.Contains('libraryBytes')) 'Library status schema is incomplete'
    }
    Assert (($status.libraries|Where-Object target -CEQ 'aarch64-linux-android').libraryPath -match ('[\\/]target[\\/]be-embed-release-'+[regex]::Escape($sourcePin.Version)+'[\\/]aarch64-linux-android[\\/]release[\\/]libwang_embed\.so$')) 'Status reported the wrong arm64 library path'
    Assert (($status.libraries|Where-Object target -CEQ 'x86_64-linux-android').libraryPath -match ('[\\/]target[\\/]be-embed-release-'+[regex]::Escape($sourcePin.Version)+'[\\/]x86_64-linux-android[\\/]release[\\/]libwang_embed\.so$')) 'Status reported the wrong x86_64 library path'
    Assert ($status.libraryPath -ceq (($status.libraries|Where-Object target -CEQ 'aarch64-linux-android').libraryPath)) 'Legacy status path must point to arm64'
    Assert ($status.librarySha256 -ceq (($status.libraries|Where-Object target -CEQ 'aarch64-linux-android').librarySha256)) 'Legacy status hash must point to arm64'
    Assert (!(Test-Path -LiteralPath (Join-Path $run '.env_local/android/toolchain'))) 'Plan/status unexpectedly installed Android modules'
    [ordered]@{ok=$true;hosts=4;target='aarch64-linux-android';ndk='27.2.12479018';noBuild=$true;noNetwork=$true;noEmulator=$true;systemJdk=$false}|ConvertTo-Json -Compress
}finally{
    if(Test-Path -LiteralPath $run){Remove-Item -LiteralPath $run -Recurse -Force}
}
