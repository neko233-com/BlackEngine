#requires -Version 7.7
# Desktop tools only. No installation, signing, user cache preparation or player export.
[CmdletBinding()]
param([ValidateSet('Plan','Stage','Verify')][string]$Action='Plan',
      [ValidateSet('Full')][string]$Profile='Full',[string]$Target,
      [string]$Out,[string]$WangExe,[switch]$WithModel=($Profile -eq 'Full'),[switch]$WithDownloader=($Profile -eq 'Full'))
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=Split-Path $PSScriptRoot
. "$root/scripts/desktop-distribution.ps1"
if ($Action -ceq 'Stage') { $null=& "$root/tools/verify-wang-toolchain.ps1" -Root $root }
$plan=Get-BeDesktopPlan -Target $Target -Profile $Profile -WithModel:$WithModel -WithDownloader:$WithDownloader
if ($Action -eq 'Plan') { $plan | ConvertTo-Json -Compress -Depth 5; return }
if ($plan.target -cne (Get-BeBootstrapTarget)) {throw 'Stage and Verify require the matching native host'}
if (!$Out) {throw 'Specify -Out DIRECTORY'}
$dest=[IO.Path]::TrimEndingDirectorySeparator($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Out))
Assert-BeRuntimePath $dest
if ($Action -eq 'Verify') {
    Test-BeDesktopInstallation $plan $dest | ConvertTo-Json -Compress
    return
}
if ([IO.Path]::Exists($dest)) { throw "Destination already exists: $dest" }
if (![IO.Directory]::Exists([IO.Path]::GetDirectoryName($dest))) {throw 'Choose an existing parent directory on the workspace volume'}
. "$root/editor/tools/resolve-compiler.ps1"
$wang=if ($WangExe) {Resolve-PublishedEditorCompiler $WangExe} else {Resolve-PublishedEditorCompiler}
Assert-BeRuntimePath $wang
Assert-BeNativeTarget $wang
$selected=Get-BeRuntimeHash $wang
$gui=Get-BeGuiRoot -Editor "$root/editor"
$lease=New-BeRunCache
try {
    $work=$lease.FullName
    $pending="$work/installation"
    Copy-BeDesktopInputs $plan $root $pending
    if($plan.target -in 'macos-arm64','windows-x64' -and $plan.profile -ceq 'Full'){
        . "$root/scripts/mac-mobile.ps1"
        Set-BeMacMobileTemplate $pending
    }
    [IO.File]::WriteAllLines("$pending/tools/native/inputs.txt",[string[]]@(Get-BeNativeInputs $root))
    $apps=New-BeDesktopApps $plan $root $work $wang
    $native=New-BeDesktopApp 'be' 'editor/src/BeCli.wang' $root $work $wang
    Copy-BeDesktopFile $native.path "$pending/$(Get-BeExecutableName be)"
    $bundle="$pending/$($plan.bundle)"
    $null=& "$root/tools/bootstrap.ps1" -Action Stage -Root $bundle -Wang $wang -Apps $apps -SplitCompiler
    foreach ($font in $plan.fonts) {Copy-BeDesktopFile "$gui/fonts/private/$font" "$bundle/bin/fonts/$font"}
    if ($plan.target -ceq 'windows-x64') {
        New-BeWindowsTools $plan $root $pending $work $wang
    }
    [IO.File]::WriteAllText("$pending/distribution.json",(Get-BeDesktopManifest $plan $pending))
    $verified=Test-BeDesktopInstallation $plan $pending
    if ($verified.compiler -cne $selected -or (Get-BeRuntimeHash $wang) -cne $selected) {
        throw 'Wang changed during staging. Retry with a stable compiler build.'
    }
    [IO.Directory]::Move($pending,$dest)
    $verified | ConvertTo-Json -Compress
} finally { Close-BeRunCache $lease }
