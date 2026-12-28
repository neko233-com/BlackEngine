#requires -Version 7.7
# Inspection is read-only. Only Install can prepare tools or open a system installer.
[CmdletBinding()]
param([ValidateSet('Status','Install')][string]$Action='Status',
      [ValidateSet('all','desktop','android','ios')][string]$Target='all',
      [string]$Mirror=$env:BLACKENGINE_PLATFORM_MIRROR,[switch]$Simulator,[switch]$AcceptLicenses,
      [switch]$Summary)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
. "$PSScriptRoot/bootstrap/runtime.ps1"
. "$PSScriptRoot/player-host.ps1"
$engine=Split-Path $PSScriptRoot
$installed=[bool](Get-BeInstalledBundle)
$install=$Action -eq 'Install'
$offline=$env:BLACKENGINE_OFFLINE -eq '1'
if ($install -and $Target -eq 'all') {throw 'Choose desktop, android or ios to install'}
if ($Simulator -and $Target -ne 'ios') {throw 'Simulator is an iOS option'}
if ($AcceptLicenses -and $Target -ne 'android') {throw 'Android license confirmation only applies to Android'}
$beforePath=$env:PATH
$beforeDeveloper=$env:DEVELOPER_DIR
$androidRoot=Get-BeAndroidRoot
function Test-Tool([string]$Program,[string[]]$Arguments) {
    $output=& $Program @Arguments 2>&1
    return $LASTEXITCODE -eq 0
}
function Get-PlatformState([string]$Id) {
    $missing=[Collections.Generic.List[string]]::new()
    $next=''
    $download=0
    $details=[ordered]@{}
    $supported=$true
    if ($Id -eq 'desktop') {
        if ($installed -and [IO.File]::Exists("$PSScriptRoot/wang-compiler.ps1")) {
            $compiler=& "$PSScriptRoot/wang-compiler.ps1" -Action Status | ConvertFrom-Json
            $details.wang=$compiler.version
            if (!$compiler.installed) {$missing.Add('Wang '+$compiler.version)}
        } elseif($installed) {
            $bundle=Get-BeInstalledBundle
            $meta=Get-Content "$bundle/runtime.json" -Raw|ConvertFrom-Json -AsHashtable
            $details.wang=(Get-BeSdkLock).version
            if((Get-BeRuntimeHash "$bundle/$($meta.wang.file)") -cne $meta.wang.sha256){$missing.Add('Wang Release')}
        } else {
            try {$details.wang=Get-Wang} catch {$missing.Add('Wang Release')}
        }
        $node=Get-BePlayerNode
        if (!$node) {$missing.Add('Node.js 22.15+')}
        $details.node=$node
        if ($IsMacOS -and !(Test-Tool /usr/bin/xcrun @('--sdk','macosx','--find','clang'))) {
            $missing.Add('Command Line Tools');$next='xcode-select --install'
        }
        if ($IsWindows -and !(Get-Command cl.exe -ErrorAction SilentlyContinue) -and
            !(Test-Path "${env:ProgramFiles(x86)}/Microsoft Visual Studio/Installer/vswhere.exe")) {
            $missing.Add('Visual Studio C++ Build Tools');$next='https://visualstudio.microsoft.com/visual-cpp-build-tools/'
        }
    } elseif ($Id -eq 'android') {
        $android=& "$PSScriptRoot/android/ensure-toolchain.ps1" -Action status -Root $androidRoot | ConvertFrom-Json
        $details.root=$android.toolchainRoot
        $details.progress=$android.progress
        $details.components=@('Temurin 17','SDK 35','Build Tools 35.0.0','NDK 27.2.12479018','CMake 3.22.1','bundletool 1.18.3')
        foreach ($item in $android.missing) { $missing.Add($item) }
        if (!$android.installed) {$next='be platform install android --accept-licenses'}
    } else {
        $supported=$IsMacOS -and (Get-BeBootstrapTarget) -eq 'macos-arm64'
        if (!$supported) {$missing.Add('macOS arm64');$next='Use a Mac with Xcode'}
        elseif (!$env:DEVELOPER_DIR -or !(Test-Path "$env:DEVELOPER_DIR/usr/bin/xcodebuild")) {
            $missing.Add('Xcode');$next='https://apps.apple.com/app/xcode/id497799835'
        } else {
            $details.xcode=$env:DEVELOPER_DIR
            if ($installed -and !(Get-BeXcodeGen)) {$missing.Add('XcodeGen')}
            if (!(Test-Tool /usr/bin/xcodebuild @('-checkFirstLaunchStatus'))) {
                $missing.Add('Xcode first launch');$next='Finish setup in Xcode and accept the Apple license'
            } else {
                if (!(Test-Tool /usr/bin/xcrun @('--sdk','iphoneos','--show-sdk-path'))) {$missing.Add('iPhoneOS SDK')}
                if (!(Test-Tool /usr/bin/xcrun @('--sdk','iphoneos','metal','--version'))) {$missing.Add('Metal Toolchain')}
                $runtimes=& /usr/bin/xcrun simctl list runtimes available 2>$null
                $details.simulator=[bool]($runtimes -match '^iOS ')
                if ($Simulator -and !$details.simulator) {$missing.Add('iOS Simulator')}
            }
        }
    }
    if ($Id -ne 'desktop' -and $installed -and $supported) {
        $module=& "$PSScriptRoot/platform-runtime.ps1" -Target $Id
        $details.runtime=$module.file
        if (!$module.installed) {$missing.Add('Wang Embed');$download=$module.bytes}
    }
    if ($missing.Count -and !$next) {$next="be platform install $Id"}
    [ordered]@{id=$Id;supported=$supported;ready=(!$missing.Count);missing=$missing.ToArray();next=$next;runtimeBytes=$download;details=$details}
}
try {
    if ($IsMacOS -and !$env:DEVELOPER_DIR -and (Test-Path /Applications/Xcode.app/Contents/Developer)) {
        $env:DEVELOPER_DIR='/Applications/Xcode.app/Contents/Developer'
    }
    if ($install) {
        $state=Get-PlatformState $Target
        if (!$state.supported) {throw $state.next}
        if ($Target -eq 'android' -and $state.next -like '*--accept-licenses' -and !$AcceptLicenses) {
            throw 'Review the Android SDK terms at https://developer.android.com/studio/terms and use --accept-licenses if you agree.'
        }
        if ($Target -eq 'ios' -and ($state.missing -contains 'Xcode' -or $state.missing -contains 'Xcode first launch')) {
            if ($offline) {throw $state.next}
            if ($state.missing -contains 'Xcode') { & /usr/bin/open 'macappstore://apps.apple.com/app/xcode/id497799835' }
            else { & /usr/bin/open -a Xcode }
        } else {
            if ($installed) {$null=Initialize-BeToolchain}
            else {$null=Get-Wang}
            $node=Get-BePlayerNode -Ensure
            $env:PATH=(Split-Path $node)+[IO.Path]::PathSeparator+$env:PATH
            if ($Target -eq 'desktop') {
                if (!$offline) {$null=Get-BeIconRenderer $PSScriptRoot}
                if ($IsMacOS -and $state.missing -contains 'Command Line Tools' -and !$offline) { & /usr/bin/xcode-select --install }
                if ($IsWindows -and $state.next -like 'https://*' -and !$offline) {Start-Process $state.next}
            } else {
                if ($installed) {$null=& "$PSScriptRoot/platform-runtime.ps1" -Target $Target -Action Install -Mirror $Mirror}
                if ($Target -eq 'android') {
                    if ($offline -and $state.next -like '*--accept-licenses') {throw 'Android tools unavailable offline'}
                    $null=& "$PSScriptRoot/android/ensure-toolchain.ps1" -Action ensure -Root $androidRoot -RequireCached:(!$AcceptLicenses)
                } elseif ($IsMacOS) {
                    if ($installed) {$null=Get-BeXcodeGen -Ensure}
                    if ($state.missing -contains 'Metal Toolchain') {
                        if ($offline) {throw 'Metal Toolchain unavailable offline'}
                        & /usr/bin/xcodebuild -downloadComponent metalToolchain | Out-Host
                        if ($LASTEXITCODE) {throw 'Metal Toolchain installation failed'}
                    }
                    if ($state.missing -contains 'iOS Simulator' -or $state.missing -contains 'iPhoneOS SDK') {
                        if ($offline) {throw 'iOS platform unavailable offline'}
                        & /usr/bin/xcodebuild -downloadPlatform iOS | Out-Host
                        if ($LASTEXITCODE) {throw 'iOS platform installation failed'}
                    }
                }
            }
        }
    }
    $selected=if ($Target -eq 'all') {@('desktop','android','ios')} else {@($Target)}
    $results=@(foreach ($id in $selected) {Get-PlatformState $id})
    if ($Summary) {
        $row=$results[0]
        [ordered]@{ready=$row.ready;target=$row.id;missing=($row.missing -join ', ');next=$row.next}|ConvertTo-Json -Compress
    } else {
        [ordered]@{format='be.platform-setup/1';host=Get-BeBootstrapTarget;action=$Action;platforms=$results}|ConvertTo-Json -Depth 8 -Compress
    }
} finally {$env:PATH=$beforePath;$env:DEVELOPER_DIR=$beforeDeveloper}
