#requires -Version 7.7
# Pure plans and in-memory WiX XML only. No compiler, archive, installer or stage.
param([switch]$Source)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=Split-Path $PSScriptRoot
. "$root/scripts/windows-release.ps1"
function Assert-BePlanRejected([scriptblock]$Action,[string]$Message) {
    try { $null=& $Action } catch {
        if ($_.Exception.Message -notlike "$Message*") { throw }
        return
    }
    throw "Expected rejection: $Message"
}
function Read-BeTestPlan([hashtable]$Options) {
    $json=@(& "$root/scripts/pack.ps1" -Plan @Options)
    if ($json.Count -ne 1) { throw 'Release plan must be a single line' }
    $json[0] | ConvertFrom-Json
}
$zip=Read-BeTestPlan @{}
$off=Read-BeTestPlan @{Msi=$false}
$msi=Read-BeTestPlan @{Msi=$true}
if ($zip.format -cne 'zip' -or !$zip.portable -or $zip.install -or $zip.msi -or $null -ne $zip.installer -or
    $zip.artifact -cne "dist/blackengine-$($zip.version)-windows-x64.zip" -or $off.artifact -cne $zip.artifact) {
    throw 'Default and explicit false must select the portable ZIP'
}
if ($msi.format -cne 'msi' -or $msi.portable -or $msi.install -or !$msi.msi -or
    $msi.artifact -cne "dist/blackengine-$($zip.version)-windows-x64.msi" -or
    ($zip.inputs -join '|') -cne ($msi.inputs -join '|') -or ($zip.required -join '|') -cne ($msi.required -join '|')) {
    throw 'Installer must select the same engine, editor and tool inputs'
}
foreach ($file in 'BlackEngine-Editor.exe','studio.ps1','scripts/guard.ps1','scripts/editor.ps1',
    'pm/blackengine-PM.exe','pm/pm.html','tools/asset-library.ps1','packages/asset-library/src/Library.wang',
    'packages/ui-presets/wang.assets.json','packages/ui-presets/assets/art/items.png',
    'packages/ui-presets/assets/audio/select.wav','packages/shader2d/wang.toml') {
    if ($file -cnotin $zip.required) { throw "Missing required input $file" }
    if ($file -match '^(scripts|tools|packages)/' -and $Matches[1] -notin $zip.inputs) { throw "Outside tracked inputs: $file" }
}
foreach ($path in 'dist','build','pm/build.ps1','.') {
    if ($path -in $zip.inputs) { throw "Unexpected source root: $path" }
}
$files=@($zip.required)+@('templates/sources/demo2d/src/main.wang','tools/path with spaces/a&b.ps1')
Assert-BeWindowsPayload $zip $files
Assert-BePlanRejected { Assert-BeWindowsPayload $zip ($files -cne 'pm/pm.html') } 'Missing release input'
foreach ($bad in '../x','dist/cache.dat','tools/x.msi','x/private.pfx','STUDIO.ps1','examples/./file','x/$(var.Source)') {
    Assert-BePlanRejected { Assert-BeWindowsPayload $zip ($files + $bad) } 'Unsafe or duplicate'
}
Assert-BePlanRejected { New-BeWindowsInstallerSource $zip $files } 'Installer authoring requires'
Assert-BePlanRejected { Read-BeTestPlan @{Version='../0.4.0'} } 'Invalid version'
Assert-BePlanRejected { Read-BeTestPlan @{Msi=$true; Version='1.0.0-preview.255'} } 'MSI preview'
Assert-BePlanRejected { Read-BeTestPlan @{Msi=$true; Version='256.0.0'} } 'MSI version'
$prev=[version]'0.0.0'
foreach($v in '0.4.0-preview.1','0.4.0-preview.2','0.4.0','0.4.1-preview.1','0.4.1','255.255.255'){
    $meta=(Read-BeTestPlan @{Msi=$true; Version=$v}).installer
    if ([version]$meta.version -le $prev -or $meta.upgradeCode -cne $msi.installer.upgradeCode) {
        throw "Upgrade ordering failed at $v"
    }
    $prev=[version]$meta.version
}
$xml=New-BeWindowsInstallerSource $msi $files
$pkg=$xml.DocumentElement.FirstChild
if ($pkg.GetAttribute('Scope') -cne 'perUser' -or $pkg.GetAttribute('Name') -cne 'BlackEngine Tools' -or
    $pkg.GetAttribute('UpgradeCode') -in '5E27C451-BC65-41EC-A0F0-F63470E73D74','5B119C4C-E68A-495B-9C19-8CEA20C3FC2F' -or
    !$xml.SelectSingleNode("//*[@Id='LocalAppDataFolder']/*[@Name='Programs']/*[@Id='INSTALLFOLDER' and @Name='BlackEngine']")) {
    throw 'Unrelated installer identity or wrong per-user root'
}
$link=$xml.SelectSingleNode("//*[@Id='ProgramMenuFolder']//*[@Id='StudioLink']")
if ($link.GetAttribute('Target') -cne '[BE_PWSH]' -or
    $link.GetAttribute('Arguments') -cne '-NoProfile -File "[#StudioLauncher]"' -or
    $link.GetAttribute('WorkingDirectory') -cne 'INSTALLFOLDER' -or
    $xml.SelectSingleNode("//*[@Id='StudioLauncher']").GetAttribute('Name') -cne 'studio.ps1' -or
    $xml.SelectSingleNode("//*[local-name()='CustomAction']")) { throw 'Unexpected launch or install action' }
$all=$xml.SelectNodes("//*[local-name()='File']")
if ($all.Count -ne $files.Count) { throw 'Lost installer files' }
foreach ($node in $all) {
    $rel=$node.GetAttribute('Name')
    $dir=$node.ParentNode.ParentNode
    while ($dir.GetAttribute('Id') -cne 'INSTALLFOLDER') {
        $rel=$dir.GetAttribute('Name')+'/'+$rel
        $dir=$dir.ParentNode
    }
    if ($rel -cnotin $files -or $node.GetAttribute('Source') -cne ('$(var.Payload)\'+$rel.Replace('/','\'))) {
        throw "Bad installer path: $rel"
    }
}
foreach ($component in $xml.SelectNodes("//*[local-name()='Component']")) {
    $id=$component.GetAttribute('Id')
    if (!$xml.SelectSingleNode("//*[local-name()='ComponentRef' and @Id='$id']") -or
        !$component.SelectSingleNode("*[local-name()='RegistryValue' and @Root='HKCU' and @KeyPath='yes']")) {
        throw "Orphan installer component: $id"
    }
}
$report=[ordered]@{ok=$true;default=$zip.format;optIn=$msi.format;xmlFixtureFiles=$files.Count;built=$false;installed=$false}
if($Source){
    . "$root/tools/resolve-gui.ps1"
    $selection=Get-BeWindowsPayload $msi $root
    foreach($rel in $selection.inputs){
        $file=Get-Item -LiteralPath "$root/$rel" -Force
        if($file.PSIsContainer -or $file.LinkType){throw "Bad source file: $rel"}
    }
    $planXml=New-BeWindowsInstallerSource $msi $selection.files
    $report.sourceFiles=$selection.inputs.Count
    $report.plannedFiles=$planXml.SelectNodes("//*[local-name()='File']").Count
    if($report.plannedFiles -ne $selection.files.Count){throw 'Incomplete installer file set'}
    foreach($group in 'minimap','audio','inventory'){
        $null=& "$root/tools/asset-library.ps1" -Action verify -Package "$root/packages/ui-presets" -Group $group
    }
}
$report | ConvertTo-Json -Compress
