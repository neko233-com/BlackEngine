#requires -Version 7.5
param([Parameter(Mandatory)][string]$Msi, [string]$BaseTexture, [string]$BaseAudio, [string]$Scene, [string]$GraphRgb, [string]$ExpectedIcon,
      [string]$BaseScene, [switch]$Game, [string]$Project, [switch]$Portrait, [switch]$Sprites,
      [System.Collections.IDictionary]$Identity,[switch]$WideEmbeddedPng,
      [ValidateSet('d3d12')][string]$GraphicsBackend='d3d12')
$ErrorActionPreference = 'Stop'
if ($WideEmbeddedPng -and (!$Game -or !$Project -or !$Identity -or $Sprites -or !$BaseTexture -or !$BaseScene)) {
    throw 'WideEmbeddedPng verification requires an identified 3D project and embedded scene and texture'
}
$msiFile = Get-Item -LiteralPath $Msi
. "$PSScriptRoot/identity.ps1"
if ([bool]$Game -ne [bool]$Identity) { throw 'Project installation requires a player identity' }
$layout=Get-PlayerLayout $Identity
$dir = [IO.Directory]::CreateDirectory("$PSScriptRoot/../../$($layout.Evidence)/installed").FullName
$dest = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) $layout.Install
$reg = 'HKCU:\'+$layout.Registry
$shortcut = Join-Path ([Environment]::GetFolderPath('Programs')) $layout.Link
$installer = New-Object -ComObject WindowsInstaller.Installer
$db = $installer.OpenDatabase($msiFile.FullName,0)
function Read-MsiProperty([string]$Name) {
    $query = $db.OpenView("SELECT Value FROM Property WHERE Property = '$Name'")
    try { [void]$query.Execute(); $query.Fetch().StringData(1) } finally { [void]$query.Close() }
}
$product=Read-MsiProperty 'ProductCode'
$upgrade=Read-MsiProperty 'UpgradeCode'
if ($Game -and ([guid]$upgrade -ne [guid]$layout.Upgrade -or
    (Read-MsiProperty 'ProductVersion') -cne $layout.Version -or
    (Read-MsiProperty 'ProductName') -cne $layout.Display)) { throw 'Unexpected MSI identity' }
if (!$Game -and [guid]$upgrade -ne [guid]'5B119C4C-E68A-495B-9C19-8CEA20C3FC2F') { throw 'Not the sample player MSI' }
if ($Game) {
    foreach ($item in (Split-Path (Split-Path $dest)),(Split-Path $dest),$dest,$shortcut) {
        if ((Test-Path -LiteralPath $item) -and ((Get-Item -LiteralPath $item -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Refusing a linked player location: $item"
        }
    }
    if ((Test-Path -LiteralPath $shortcut) -and !(Test-Path -LiteralPath $reg)) { throw 'Unmanaged shortcut' }
}
if ((Test-Path -LiteralPath $dest) -and !(Test-Path -LiteralPath $reg)) {
    throw "Refusing to overwrite an unmanaged directory: $dest"
}
$install = @{
    FilePath = "$env:SystemRoot/System32/msiexec.exe"
    ArgumentList = @('/i', ('"'+$msiFile.FullName+'"'), '/qn', '/norestart', '/L*v', ('"'+$dir+'\install.log"'))
    Wait = $true
    PassThru = $true
    WindowStyle = 'Hidden'
}
$code = (Start-Process @install).ExitCode
if ($code) { throw "msiexec returned $code; see $dir/install.log" }
if ((Get-ItemPropertyValue -LiteralPath $reg -Name Path).TrimEnd('\') -ne $dest) {
    throw 'Installer directory registry check failed'
}
if (!(Test-Path -LiteralPath $shortcut -PathType Leaf)) { throw 'Start menu shortcut missing' }
foreach ($name in 'BlackEnginePlayer.exe','update-player.ps1','update-bundle.ps1') {
    $installed = (Get-FileHash -LiteralPath "$dest/$name").Hash
    if ($installed -ne (Get-FileHash -LiteralPath "$($msiFile.DirectoryName)/$name").Hash) { throw "Installed file differs: $name" }
}
$exe = "$dest\BlackEnginePlayer.exe"
if ($Game) {
    $registration=Get-ItemProperty -LiteralPath $reg
    if ($registration.Id -cne $layout.Id -or $registration.Version -cne $layout.Version -or
        $registration.Build -ne [string]$layout.Build -or $installer.ProductState($product) -ne 5) {
        throw 'Project version or installation registration mismatch'
    }
    [ordered]@{
        applicationId=$layout.Id; title=$layout.Title; version=$layout.Version; build=$layout.Build
        productCode=$product; upgradeCode=$upgrade; exe=$exe; shortcut=$shortcut; cache=$layout.Cache
        exeSHA256=(Get-FileHash -LiteralPath $exe).Hash; msiSHA256=(Get-FileHash -LiteralPath $msiFile.FullName).Hash
    } | ConvertTo-Json | Set-Content -LiteralPath "$dir/installation.json"
}
if ($ExpectedIcon) {
    $link = (New-Object -ComObject WScript.Shell).CreateShortcut($shortcut)
    $iconPath = $link.IconLocation -replace ',\s*\d+$',''
    $arpIcon = [Environment]::ExpandEnvironmentVariables($installer.ProductInfo($product,'ProductIcon'))
    if (!$arpIcon -or $link.TargetPath -ne $exe) { throw 'Missing installed app icon or shortcut target' }
    foreach ($path in $iconPath,$arpIcon) {
        if ((Get-FileHash -LiteralPath $path.Trim('"')).Hash -ne (Get-FileHash -LiteralPath $ExpectedIcon).Hash) { throw "Installed icon mismatch: $path" }
    }
    Add-Type -AssemblyName System.Drawing
    $ico = [Drawing.Icon]::ExtractAssociatedIcon($exe)
    if (!$ico) { throw 'No executable icon' }
    try { $bmp = $ico.ToBitmap(); try { $bmp.Save("$dir/app.png",[Drawing.Imaging.ImageFormat]::Png) } finally { $bmp.Dispose() } } finally { $ico.Dispose() }
    'Installed MSI icon and shortcut matched'
}
& "$PSScriptRoot/probe.ps1" $exe $dir -BaseTexture $BaseTexture -BaseAudio $BaseAudio -Scene $Scene -GraphRgb $GraphRgb -BaseScene $BaseScene -Game:$Game -Project $Project -Portrait:$Portrait -Sprites:$Sprites -Identity $Identity -GraphicsBackend $GraphicsBackend -WideEmbeddedPng:$WideEmbeddedPng
"Installed and verified: $exe"
