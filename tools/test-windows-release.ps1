#requires -Version 7.7
# Pure plans and in-memory WiX XML only. No compiler, archive, installer or stage.
param([switch]$Source)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=Split-Path $PSScriptRoot
. "$root/scripts/windows-release.ps1"
$workflow=Get-Content -LiteralPath "$root/.github/workflows/windows-desktop.yml" -Raw
if(!$workflow.Contains('BlackEngine/editor/wang-release.json') -or
    !$workflow.Contains('$record.commit -cne (git -C wang rev-parse HEAD)') -or
    !$workflow.Contains('--editor-entry') -or
    !$workflow.Contains('$pin.compilerSha256') -or !$workflow.Contains('$pin.archiveSha256')){
    throw 'Windows packaging must verify one published source, SDK and Editor compiler'
}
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
function Assert-BeFullSelection($Release,[bool]$Model,[bool]$Downloader) {
    if ($Release.profile -cne 'Full' -or $Release.withModel -ne $Model -or $Release.withDownloader -ne $Downloader) {
        throw 'Windows Full component selection mismatch'
    }
    $bin='bootstrap/windows-x64/bin'
    foreach ($path in "$bin/Model.exe","$bin/MmdInspect.exe",'tools/model-preview.ps1') {
        if (($path -cin $Release.required) -ne $Model) {throw "Wrong Model selection: $path"}
    }
    foreach ($path in "$bin/WangFetch.exe",'tools/plugin.ps1') {
        if (($path -cin $Release.required) -ne $Downloader) {throw "Wrong downloader selection: $path"}
    }
    foreach ($path in "$bin/Reef.exe","$bin/Dungeon.exe",'tools/asset-guid.ps1','tools/asset-guid-map.ps1') {
        if ($path -cnotin $Release.required) {throw "Full profile lost $path"}
    }
}
Assert-BeFullSelection $zip $true $true
Assert-BeFullSelection $msi $true $true
Assert-BeFullSelection (Get-BeWindowsReleasePlan -Version $zip.version) $true $true
Assert-BeFullSelection (Read-BeTestPlan @{WithModel=$false}) $false $true
Assert-BeFullSelection (Read-BeTestPlan @{Msi=$true; WithDownloader=$false}) $true $false
$trimmed=Read-BeTestPlan @{Msi=$true; WithModel=$false; WithDownloader=$false}
Assert-BeFullSelection $trimmed $false $false
Assert-BePlanRejected { Assert-BeWindowsPayload $trimmed $zip.required } 'Unsafe or duplicate'
Assert-BePlanRejected { Assert-BeWindowsPayload $zip $trimmed.required } 'Missing release input'
$full=Get-BeDesktopPlan -Target windows-x64 -Profile Full
if (($full.files -join '|') -cne ($zip.required -join '|')) {throw 'Desktop and Windows Full default plans disagree'}
if ($zip.format -cne 'zip' -or !$zip.portable -or $zip.install -or $zip.msi -or $null -ne $zip.installer -or
    $zip.artifact -cne "dist/blackengine-$($zip.version)-windows-x64.zip" -or $off.artifact -cne $zip.artifact) {
    throw 'Default and explicit false must select the portable ZIP'
}
if ($msi.format -cne 'msi' -or $msi.portable -or $msi.install -or !$msi.msi -or
    $msi.artifact -cne "dist/blackengine-$($zip.version)-windows-x64.msi" -or
    ($zip.inputs -join '|') -cne ($msi.inputs -join '|') -or ($zip.required -join '|') -cne ($msi.required -join '|')) {
    throw 'Installer must select the same engine, editor and tool inputs'
}
if ($zip.launcher -cne 'bootstrap/windows-x64/bin/Editor.exe' -or $zip.launcher -cne $msi.launcher) {throw 'Expected a prebuilt native launcher'}
foreach ($file in $zip.launcher,'bootstrap/windows-x64/bin/DesktopRuntimeProbe.exe','bootstrap/windows-x64/bin/Reef.exe',
    'bootstrap/windows-x64/bin/Pet.exe','bootstrap/windows-x64/bin/Dungeon.exe','bootstrap/windows-x64/blackengine-wang-windows-x64.exe',
    'distribution.json','Projects/Demo3D/blackengine.project.json','BlackEngine-Editor.exe','studio.ps1','scripts/guard.ps1','scripts/editor.ps1',
    'pm/blackengine-PM.exe','pm/pm.html','tools/asset-library.ps1','packages/asset-library/src/Library.wang',
    'packages/ui-presets/wang.assets.json','packages/ui-presets/assets/art/items.png',
    'packages/ui-presets/assets/audio/select.wav','packages/shader2d/wang.toml','tools/windows/preview.ps1',
    'tools/player.ps1','tools/stage-game.ps1','src/tools/ModulePack.wang','src/WindowsPlayer.wang',
    'editor/wang-release.json','tools/windows/build-embed.ps1','tools/windows/emit-embed.ps1','tools/windows/embed-sdk.ps1',
    'sdk/windows-x64/wang_embed.lib','sdk/windows-x64/windows-embed.json','tools/ios/WangEmbed.h',
    'platforms/windows/module.json','platforms/windows/SKILL.md',
    'tools/android/build-embed.ps1','tools/android/ensure-toolchain.ps1','tools/android/emit-player-embed.ps1',
    'tools/android/android-toolchain.json','platforms/android/module.json','platforms/android/SKILL.md',
    'tools/apple/build-embed.ps1','tools/ios/embed-lock.ps1') {
    if ($file -cnotin $zip.required) { throw "Missing required input $file" }
    if ($file -match '^sdk/' -and $file -cin $zip.inputs) {throw "SDK must be a generated file: $file"}
    if ($file -match '^(scripts|tools|packages|platforms)/' -and $file -cnotin $zip.inputs) { throw "Outside tracked inputs: $file" }
}
foreach ($path in 'dist','build','pm/build.ps1','.','tools/android/WebPlayerActivity.java','tools/android/pack-webview.ps1') {
    if ($path -in $zip.inputs) { throw "Unexpected source root: $path" }
}
$files=@($zip.required)
Assert-BeWindowsPayload $zip $files
Assert-BePlanRejected { Assert-BeWindowsPayload $zip ($files -cne 'pm/pm.html') } 'Missing release input'
foreach ($bad in '../x','dist/cache.dat','tools/x.msi','x/private.pfx','STUDIO.ps1','examples/./file','x/$(var.Source)',
    'bootstrap/windows-x64/unknown.zip','editor/tests/headless/Backend.wang','templates/sprites.test.wang.in','assets/user.pmx') {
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
if ($link.GetAttribute('Target') -cne '[#StudioLauncher]' -or $link.GetAttribute('Arguments') -or
    $link.GetAttribute('WorkingDirectory') -cne 'INSTALLFOLDER' -or
    $xml.SelectSingleNode("//*[@Id='StudioLauncher']").GetAttribute('Source') -cne '$(var.Payload)\bootstrap\windows-x64\bin\Editor.exe' -or
    $xml.SelectSingleNode("//*[@Id='BE_PWSH']") -or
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
