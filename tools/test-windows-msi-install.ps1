#requires -Version 7.5
# Explicit, destructive-on-success MSI lifecycle check. Requires -AllowInstall
# and an interactive user session that can run msiexec. Refuses to replace an
# existing install or touch a running BlackEngine process.
param([Parameter(Mandatory)][string]$Msi,[switch]$AllowInstall,[string]$LogDir="")
$ErrorActionPreference='Stop'
if(!$AllowInstall){ throw 'Installation test requires explicit -AllowInstall.' }
$file=Get-Item -LiteralPath $Msi -Force
if($file.PSIsContainer -or $file.LinkType -or $file.Extension -ne '.msi'){ throw 'Expected a regular MSI file.' }
$target=Join-Path $env:LOCALAPPDATA 'Programs\BlackEngine'
$shortcut=Join-Path ([Environment]::GetFolderPath('Programs')) 'BlackEngine Studio.lnk'
if(Test-Path -LiteralPath $target){ throw "Refusing to replace existing install: $target" }
if(Get-Process | Where-Object { $_.ProcessName -match '^(BlackEngine.*|blackengine)$' }){ throw 'Close BlackEngine processes first.' }
if(!$LogDir){ $LogDir=Join-Path ([IO.Path]::GetTempPath()) ('be-msi-install-'+[guid]::NewGuid().ToString('N')) }
[void][IO.Directory]::CreateDirectory($LogDir)
Push-Location $LogDir
try {
    $install=Start-Process msiexec.exe -ArgumentList @('/i', ('"'+$file.FullName+'"'), '/qn', '/norestart', '/l*v', (Join-Path $LogDir 'install.log')) -Wait -PassThru
    if($install.ExitCode -ne 0 -and $install.ExitCode -ne 3010){ throw "MSI install failed: $($install.ExitCode)" }
    $files=@(Get-ChildItem -LiteralPath $target -Recurse -File)
    if(!$files.Count -or !(Test-Path -LiteralPath (Join-Path $target 'blackengine.exe')) -or !(Test-Path -LiteralPath $shortcut)){
        throw 'Installed payload or shortcut missing.'
    }
    $link=(New-Object -ComObject WScript.Shell).CreateShortcut($shortcut)
    $workDir=[IO.Path]::TrimEndingDirectorySeparator($link.WorkingDirectory)
    $editor=Join-Path $target 'bootstrap/windows-x64/bin/Editor.exe'
    if(!(Test-Path -LiteralPath $link.TargetPath) -or $link.TargetPath -ne $editor -or
        $link.Arguments -or $workDir -ne $target){
        throw "Installed shortcut has invalid target: $($link.TargetPath) $($link.Arguments)"
    }
    . "$PSScriptRoot/../scripts/guard.ps1"
    $meta=Get-Content -LiteralPath "$target/distribution.json" -Raw | ConvertFrom-Json
    $installedVersion="$(Invoke-BeProcess (Join-Path $target 'blackengine.exe') @('--mode','version') 60)".Trim()
    if($installedVersion -cne "blackengine $($meta.release)"){ throw "Installed executable failed version check: $installedVersion" }
    $repair=Start-Process msiexec.exe -ArgumentList @('/i', ('"'+$file.FullName+'"'), '/qn', '/norestart', 'REINSTALL=ALL', 'REINSTALLMODE=vomus', '/l*v', (Join-Path $LogDir 'repair.log')) -Wait -PassThru
    if($repair.ExitCode -ne 0 -and $repair.ExitCode -ne 3010){ throw "MSI repair failed: $($repair.ExitCode)" }
    $uninstall=Start-Process msiexec.exe -ArgumentList @('/x', ('"'+$file.FullName+'"'), '/qn', '/norestart', '/l*v', (Join-Path $LogDir 'uninstall.log')) -Wait -PassThru
    if($uninstall.ExitCode -ne 0 -and $uninstall.ExitCode -ne 3010){ throw "MSI uninstall failed: $($uninstall.ExitCode)" }
    if(Test-Path -LiteralPath (Join-Path $target 'blackengine.exe')){ throw 'Executable remained after uninstall.' }
    [ordered]@{ok=$true;msi=$file.FullName;bytes=$file.Length;installedFiles=$files.Count;install=$install.ExitCode;
        repair=$repair.ExitCode;uninstall=$uninstall.ExitCode;shortcutTarget=$link.TargetPath;version=$installedVersion.Trim();
        shortcutRemoved=!(Test-Path -LiteralPath $shortcut);logs=$LogDir}|ConvertTo-Json -Compress
} finally { Pop-Location }
