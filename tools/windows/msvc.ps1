# Resolve cl and SDK without shelling out to cmd.exe.
$vswhere = Join-Path ([Environment]::GetFolderPath('ProgramFilesX86')) 'Microsoft Visual Studio/Installer/vswhere.exe'
# Host diagnostics can share vswhere's stdout. Never concatenate them into a path.
$vsOutput = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if ($LASTEXITCODE) { throw "vswhere failed: $LASTEXITCODE" }
$installations = @($vsOutput | Where-Object {
    [IO.Path]::IsPathFullyQualified($_) -and [IO.File]::Exists("$_/VC/Auxiliary/Build/Microsoft.VCToolsVersion.default.txt")
})
if (!$installations.Count) { throw 'Visual Studio MSVC x64 tools not installed' }
if ($installations.Count -ne 1) { throw 'Ambiguous Visual Studio installation path' }
$vs = $installations[0]
$vc = "$vs/VC/Tools/MSVC/" + [IO.File]::ReadAllText("$vs/VC/Auxiliary/Build/Microsoft.VCToolsVersion.default.txt").Trim()
$kits = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows Kits\Installed Roots' -ErrorAction SilentlyContinue).KitsRoot10
$sdk = if ($kits) {
    Get-ChildItem "$kits/Include" -Directory -ErrorAction SilentlyContinue |
        Where-Object { (Test-Path "$($_.FullName)/um/windows.h") -and (Test-Path "$kits/Lib/$($_.Name)/ucrt/x64/libucrt.lib") } |
        Sort-Object { [version]$_.Name } -Descending | Select-Object -First 1
}
if ($sdk) {
    $include = $sdk.FullName
    $lib = "$kits/Lib/$($sdk.Name)"
    $rc = "$kits/bin/$($sdk.Name)/x64/rc.exe"
} else {
    $packages = $env:NUGET_PACKAGES ?? "$HOME/.nuget/packages"
    $include = "$packages/microsoft.windows.sdk.cpp/10.0.26100.9457/c/Include/10.0.26100.0"
    $lib = "$packages/microsoft.windows.sdk.cpp.x64/10.0.26100.9457/c"
    $rc = "$packages/microsoft.windows.sdk.cpp/10.0.26100.9457/c/bin/10.0.26100.0/x64/rc.exe"
}
if (!(Test-Path "$include/um/windows.h") -or !(Test-Path "$lib/um/x64/user32.lib")) {
    throw 'Windows SDK headers/libraries not found; see docs/windows-player.md'
}
