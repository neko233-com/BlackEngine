#requires -Version 7.5
# Run only on a disposable native Windows x64 host. The hub's diagnostic
# path does not create a window, open a project or trigger downloads.
param([Parameter(Mandatory)][string]$Msi,[switch]$AllowInstall,[switch]$UseInstallScript,[string]$LogDir="")
$ErrorActionPreference='Stop'
if(!$AllowInstall){ throw 'Installation test requires explicit -AllowInstall.' }
if(!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString() -ne 'X64' -or
    [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture.ToString() -ne 'X64'){
    throw 'This check requires native Windows x64.'
}
$file=Get-Item -LiteralPath $Msi -Force
if($file.PSIsContainer -or $file.LinkType -or $file.Extension -ne '.msi'){ throw 'Expected a regular MSI file.' }
$target=Join-Path $env:LOCALAPPDATA 'Programs\BlackEngine'
$shortcut=Join-Path ([Environment]::GetFolderPath('Programs')) 'BlackEngine Studio.lnk'
$editor=Join-Path $target 'bootstrap/windows-x64/bin/Editor.exe'
$toml='HKCU:\Software\Classes\SystemFileAssociations\.toml\shell\BlackEngine.OpenProject'
$json='HKCU:\Software\Classes\SystemFileAssociations\.json\shell\BlackEngine.OpenProject'
foreach ($entry in $target,$shortcut,$toml,$json,'HKCU:\Software\neko233\BlackEngineTools') {
    if(Test-Path -LiteralPath $entry){ throw "Refusing to replace existing installation state: $entry" }
}
if(Get-Process | Where-Object { $_.ProcessName -match '^(BlackEngine.*|blackengine)$' }){ throw 'Close BlackEngine processes first.' }
if(!$LogDir){ $LogDir=Join-Path ([IO.Path]::GetTempPath()) ('be-msi-install-'+[guid]::NewGuid().ToString('N')) }
$LogDir=[IO.Directory]::CreateDirectory($LogDir).FullName
function Invoke-BeTestInstaller([string]$Operation,[string]$Log,[string[]]$Flags=@()) {
    $exe=Join-Path ([Environment]::SystemDirectory) 'msiexec.exe'
    $argv=@($Operation,('"'+$file.FullName+'"'),'/qn','/norestart') + $Flags + @('/l*v',('"'+(Join-Path $LogDir $Log)+'"'))
    $process=Start-Process -FilePath $exe -ArgumentList $argv -Wait -PassThru
    if($process.ExitCode -notin 0,3010){throw "MSI $Operation failed ($($process.ExitCode)). See $Log."}
    $process.ExitCode
}
function Assert-BeProjectVerb([string]$Key,[string]$Name) {
    $handler=Get-Item -LiteralPath $Key
    $command=(Get-Item -LiteralPath "$Key\command").GetValue('')
    if($command -ne ('"'+$editor+'" --project "%1"') -or $handler.GetValue('NeverDefault') -ne '1' -or
       $handler.GetValue('MultiSelectModel') -cne 'Single' -or
       $handler.GetValue('AppliesTo') -cne ('System.FileName:="'+$Name+'"')){
        throw "Invalid project verb for $Name"
    }
}
function Invoke-BeInstalledDiagnostic([string]$Executable,[string[]]$Flags,[string]$SimdMode='') {
    $info=[Diagnostics.ProcessStartInfo]::new($Executable)
    $info.WorkingDirectory=$LogDir
    $info.UseShellExecute=$false
    $info.RedirectStandardOutput=$true
    $info.RedirectStandardError=$true
    $info.StandardOutputEncoding=[Text.Encoding]::UTF8
    $info.Environment['BLACKENGINE_OFFLINE']='1'
    if($SimdMode){
        $info.Environment['BLACKENGINE_SIMD']=$SimdMode
        $null=$info.Environment.Remove('WANG_SIMD')
    }
    foreach($arg in $Flags){$info.ArgumentList.Add($arg)}
    $process=[Diagnostics.Process]::Start($info)
    try {
        $stdout=$process.StandardOutput.ReadToEndAsync()
        $stderr=$process.StandardError.ReadToEndAsync()
        if(!$process.WaitForExit(60000)){
            $process.Kill($true)
            throw "Installed diagnostic timed out: $Executable"
        }
        if($process.ExitCode -ne 0){throw "Diagnostic failed: $Executable $($stderr.Result)"}
        $stdout.Result.Trim()
    } finally {$process.Dispose()}
}
$installed=$false
Push-Location $LogDir
try {
    if($UseInstallScript){
        $sums=Join-Path $file.DirectoryName 'SHA256SUMS.txt'
        $receipt=& "$PSScriptRoot/../install.ps1" -Package $file.FullName -Checksums $sums -LogPath "$LogDir/install.log"
        if(!$receipt.Verified -or !$receipt.Installed -or $receipt.ExitCode -notin 0,3010){throw 'PowerShell installation failed.'}
        $install=$receipt.ExitCode
    }else{
        $install=Invoke-BeTestInstaller '/i' 'install.log'
    }
    $installed=$true
    $files=@(Get-ChildItem -LiteralPath $target -Recurse -File)
    if(!$files.Count -or !(Test-Path -LiteralPath (Join-Path $target 'blackengine.exe')) -or !(Test-Path -LiteralPath $shortcut)){
        throw 'Installed payload or shortcut missing.'
    }
    $link=(New-Object -ComObject WScript.Shell).CreateShortcut($shortcut)
    $workDir=[IO.Path]::TrimEndingDirectorySeparator($link.WorkingDirectory)
    if(!(Test-Path -LiteralPath $link.TargetPath) -or $link.TargetPath -ne $editor -or
        $link.Arguments -or $workDir -ne $target){
        throw "Installed shortcut has invalid target: $($link.TargetPath) $($link.Arguments)"
    }
    $meta=Get-Content -LiteralPath "$target/distribution.json" -Raw | ConvertFrom-Json -AsHashtable
    if($meta.target -cne 'windows-x64' -or $meta.profile -cne 'Full'){throw 'Unexpected installation identity.'}
    if($files.Count -ne ($meta.files.Count+1)){throw 'Unexpected installed file count.'}
    foreach($item in $files){
        $name=[IO.Path]::GetRelativePath($target,$item.FullName).Replace('\','/')
        if($name -ceq 'distribution.json'){continue}
        if($item.LinkType -or $meta.files[$name] -ine (Get-FileHash -Algorithm SHA256 -LiteralPath $item.FullName).Hash){
            throw "Installed payload digest mismatch: $name"
        }
    }
    Assert-BeProjectVerb $toml 'project.toml'
    Assert-BeProjectVerb $json 'blackengine.project.json'
    foreach($entry in $editor,(Join-Path $target 'BlackEngine-Editor.exe')){
        $startup=Invoke-BeInstalledDiagnostic $entry @('--startup-check') | ConvertFrom-Json
        if(!$startup.ok -or $startup.mode -cne 'project-hub' -or $startup.created -or $startup.project -or
            $startup.engine.Replace('/','\') -ine $target){throw "Unexpected startup for $entry"}
    }
    $be=Join-Path $target 'be.exe'
    $auto=Invoke-BeInstalledDiagnostic $be @('simd') 'auto' | ConvertFrom-Json
    $off=Invoke-BeInstalledDiagnostic $be @('simd') 'off' | ConvertFrom-Json
    if(!$auto.ok -or $auto.backend -cnotin 'scalar','sse2' -or $auto.enabled -ne ($auto.backend -ceq 'sse2') -or
       !$off.ok -or $off.enabled -or $off.backend -cne 'scalar'){throw 'Invalid installed SIMD dispatch.'}
    $installedVersion=Invoke-BeInstalledDiagnostic (Join-Path $target 'blackengine.exe') @('--mode','version')
    if($installedVersion -cne "blackengine $($meta.release)"){ throw "Installed executable failed version check: $installedVersion" }
    $repair=Invoke-BeTestInstaller '/i' 'repair.log' @('REINSTALL=ALL','REINSTALLMODE=vomus')
    Assert-BeProjectVerb $toml 'project.toml'
    Assert-BeProjectVerb $json 'blackengine.project.json'
} finally {
    try {if($installed){$uninstall=Invoke-BeTestInstaller '/x' 'uninstall.log'}} finally {Pop-Location}
}
foreach($entry in $editor,$shortcut,"$toml\command","$json\command",(Join-Path $target 'blackengine.exe')){
    if(Test-Path -LiteralPath $entry){throw "Installation state remained after uninstall: $entry"}
}
[ordered]@{ok=$true;msi=$file.FullName;bytes=$file.Length;installedFiles=$files.Count;install=$install;
    repair=$repair;uninstall=$uninstall;shortcutTarget=$link.TargetPath;version=$installedVersion.Trim();
    projectHub=$true;projectVerbs=2;script=[bool]$UseInstallScript;shortcutRemoved=$true;logs=$LogDir}|ConvertTo-Json -Compress
