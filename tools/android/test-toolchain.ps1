#requires -Version 7.5
# Offline plan/status checks for the managed native Android toolchain.
$ErrorActionPreference='Stop'
$root=Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$run=Join-Path $root "build/android-toolchain-test/$([guid]::NewGuid().ToString('N'))"
[void][IO.Directory]::CreateDirectory($run)
try{
    $ensure=Join-Path $PSScriptRoot 'ensure-toolchain.ps1'
    if(!(Test-Path -LiteralPath $ensure -PathType Leaf)){throw 'Missing managed Android toolchain installer'}
    $expected=@('platform-tools','platforms;android-35','build-tools;35.0.0','ndk;27.2.12479018','cmake;3.22.1')
    foreach($targetHost in 'windows-x64','macos-arm64','macos-x64','linux-x64'){
        $plan=& $ensure -Action plan -Root $run -HostPlatform $targetHost | ConvertFrom-Json -AsHashtable
        if($plan.format -cne 'be.android-toolchain/1' -or $plan.host -cne $targetHost){throw "Invalid Android toolchain plan for $targetHost"}
        if($plan.sdkPackages.Count -ne $expected.Count -or @($plan.sdkPackages | Where-Object {$_ -notin $expected}).Count){throw "Unexpected SDK modules for $targetHost"}
        if($plan.sdkPackages -contains 'emulator' -or $plan.sdkPackages -match '^system-images;') {throw "Android emulator entered $targetHost toolchain plan"}
        if($plan.jdk.major -ne 17 -or $plan.jdk.managed -ne $true -or $plan.jdk.systemFallback -ne $false){throw "System JDK fallback entered $targetHost plan"}
        if($plan.toolchainRoot -cne (Join-Path $run '.env_local/android/toolchain')){throw "Toolchain path is not workspace local for $targetHost"}
    }
    $status=& $ensure -Action status -Root $run -HostPlatform macos-arm64 | ConvertFrom-Json -AsHashtable
    if($status.installed -ne $false -or $status.missing.Count -lt 4){throw 'Empty toolchain status did not report missing modules'}
    if($status.progressPath -notmatch '\.env_local[\\/]android[\\/]toolchain[\\/]progress\.json'){throw 'Android install progress is not persisted under .env_local'}
    if($plan.bundletool -cne '1.18.3'){throw 'Bundletool version is not pinned to the verified release'}
    $player=Get-Content -LiteralPath (Join-Path $root 'tools/player.ps1') -Raw
    if($player -match 'pack-webview\.ps1|verify-webview\.ps1|WebRuntime'){throw 'Android player still routes through WebView'}
    $native=Get-Content -LiteralPath (Join-Path $root 'tools/pack-apk.wang.ps1') -Raw
    if($native -match 'Assert-BeEmbedHostRequired|wang C\+\+ emitter backend has been removed'){throw 'Android native packer still has the retired emitter gate'}
    $embedHeader=Get-Content -LiteralPath (Join-Path $root 'tools/ios/WangEmbed.h') -Raw
    if($embedHeader -notmatch '#define\s+WANG_EMBED_ABI_VERSION\s+2'){throw 'Apple and Android hosts do not declare current Wang Embed ABI 2'}
    if($native -match '\$env:JAVA_HOME\s*\}' -or $native -match 'if\s*\(!\$Jdk\).*\$env:JAVA_HOME'){throw 'Android packer can fall back to a system JDK'}
    $installer=Get-Content -LiteralPath $ensure -Raw
    if($installer -notmatch 'Write-ProgressState' -or $installer -notmatch "'sdk'\s+'install'"){throw 'Android module installation does not emit tracked progress or use the managed Android CLI'}
    if($installer -match 'launchctl|qemu-system|system-images;'){throw 'Android module installation touches emulator services or images'}
    [ordered]@{ok=$true;hosts=4;modules=$expected.Count;noEmulator=$true;noSystemJdk=$true}|ConvertTo-Json -Compress
}finally{
    if(Test-Path -LiteralPath $run){Remove-Item -LiteralPath $run -Recurse -Force}
}
