#requires -Version 7.7
# Plan generation and WiX authoring are pure. Only Publish-BeWindowsMsi calls WiX.
function Find-BeWixCompiler([string]$Root) {
    $candidates = [Collections.Generic.List[string]]::new()
    if ($env:WIX_EXE) { $candidates.Add($env:WIX_EXE) }
    $local = Join-Path $Root 'build/wix5/wix.exe'
    if ([IO.File]::Exists($local)) { $candidates.Add($local) }
    foreach ($name in 'wix.exe','wix') {
        $cmd = Get-Command $name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($cmd -and $cmd.Source) { $candidates.Add($cmd.Source) }
    }
    foreach ($base in @($env:ProgramFiles, ${env:ProgramFiles(x86)})) {
        if (!$base) { continue }
        foreach ($dir in (Get-ChildItem -LiteralPath $base -Directory -Filter 'WiX Toolset*' -ErrorAction SilentlyContinue | Sort-Object Name -Descending)) {
            $exe = Join-Path $dir.FullName 'bin/wix.exe'
            if ([IO.File]::Exists($exe)) { $candidates.Add($exe) }
        }
    }
    $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($candidate in $candidates) {
        if (!$candidate -or ![IO.File]::Exists($candidate)) { continue }
        $full = [IO.Path]::GetFullPath($candidate)
        if ($seen.Add($full)) { return $full }
    }
    return $null
}

function Get-BeWindowsReleasePlan {
    param([Parameter(Mandatory)][string]$Version,[switch]$Msi)
    if ($Version -cnotmatch '\A[0-9]+(\.[0-9]+){2}(-[a-zA-Z0-9.-]+)?\z') { throw "Invalid version: $Version" }
    $name="blackengine-$Version-windows-x64"
    $kind='zip'
    $installer=$null
    if ($Msi) {
        # Preserve prerelease ordering in the three numeric MSI fields.
        if ($Version -cnotmatch '\A(0|[1-9]\d{0,2})\.(0|[1-9]\d{0,2})\.(0|[1-9]\d{0,2})(?:-preview\.(0|[1-9]\d{0,2}))?\z') {
            throw 'MSI version must be X.Y.Z or X.Y.Z-preview.N'
        }
        $major=[int]$Matches[1]; $minor=[int]$Matches[2]; $patch=[int]$Matches[3]
        $rank=255
        if ($Matches.ContainsKey(4)) {
            $rank=[int]$Matches[4]
            if ($rank -ge 255) { throw 'MSI preview index must be in 0..254' }
        }
        if ($major -gt 255 -or $minor -gt 255 -or $patch -gt 255) { throw 'MSI version parts must be in 0..255' }
        $kind='msi'
        $installer=[ordered]@{
            name='BlackEngine Tools'; scope='perUser'; version="$major.$minor.$($patch*256+$rank)"
            upgradeCode='4FCC248B-7179-46A3-89A2-6C04995EEF2B'
            directory='%LOCALAPPDATA%\Programs\BlackEngine'
            shortcut='BlackEngine Studio'; authoring='WiX 5'
        }
    }
    [pscustomobject]@{
        product='BlackEngine Tools'; version=$Version; name=$name
        format=$kind; msi=[bool]$Msi; portable=!$Msi; install=$false
        artifact="dist/$name.$kind"; checksum='dist/SHA256SUMS.txt'; launcher='studio.ps1'
        installer=$installer
        # Git pathspecs only. Never enumerate the caller's project or a previous dist tree.
        inputs=@('README.md','wang.toml','docs','scripts','tools','assets','packages','src',
            'templates','web','minigame','examples/preview','examples/input','editor/examples',
            'editor/docs','editor/src','editor/tools','editor/tests/headless','editor/build.ps1','editor/wang.toml',
            'editor/wang.lock','pm/README.md','pm/docs','pm/skills')
        required=@('studio.ps1','blackengine.exe','blackengine-studio.exe','BlackEngine-Editor.exe',
            'pm/blackengine-PM.exe','pm/pm.html','fonts/NotoSansSC-Regular.ttf','fonts/NotoSerifSC-Regular.ttf',
            'fonts/OFL-NotoSansSC.txt','fonts/OFL-NotoSerifSC.txt','assets/branding/default/app.ico',
            'scripts/editor.ps1','scripts/guard.ps1','tools/be.ps1','tools/templates.ps1','templates/catalog.json',
            'tools/asset-library.ps1','packages/ui-presets/wang.toml','packages/ui-presets/src/presets.wang',
            'packages/ui-presets/wang.assets.json','packages/ui-presets/assets/minimap.catalog.json',
            'packages/ui-presets/assets/inventory.catalog.json','packages/ui-presets/assets/audio.catalog.json',
            'packages/ui-presets/assets/art/terrain.png','packages/ui-presets/assets/art/items.png',
            'packages/ui-presets/assets/audio/select.wav','packages/shader2d/wang.toml',
            'packages/shader2d/src/shader2d.wang','packages/shader2d/wang.lock',
            'packages/asset-library/wang.toml','packages/asset-library/src/library.wang',
            'tools/preview-field-guide.ps1','packages/asset-library/examples/field-guide/wang.toml',
            'packages/asset-library/examples/field-guide/wang.lock','packages/asset-library/examples/field-guide/src/main.wang')
    }
}

function Assert-BeWindowsPayload($Plan,[string[]]$Files) {
    $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($rel in $Files) {
        if ($rel -match '(^|/)(\.{1,2}|\.git|)(/|$)|[\x00-\x1f:\\*?"<>|]|[. ](/|$)|\$\(|!\(' -or
            $rel -match '^(build|dist|\.wang-tmp)/|\.(zip|msi|pfx|p12|key)$' -or !$seen.Add($rel)) {
            throw "Unsafe or duplicate release path: $rel"
        }
    }
    foreach ($rel in $Plan.required) {
        if ($rel -cnotin $Files) { throw "Missing release input: $rel" }
    }
}

function Get-BeWindowsPayload($release,[string]$root) {
    $git=Get-BeGuiGit
    $paths=$release.inputs
    $inputs=@(& $git -C $root -c core.quotePath=false ls-files -- @paths)
    if ($LASTEXITCODE -or !$inputs) { throw 'Cannot enumerate engine source inputs' }
    $entries = @(
        @{ Src = "src\main.wang";              Out = "build\pack-main";   Exe = "blackengine.exe" },
        @{ Src = "src\editor\desktop.wang";    Out = "build\pack-studio"; Exe = "blackengine-studio.exe"; Backend = "vm" }
    )
    $mario = Join-Path $root "src\game\run_mario.wang"
    if (Test-Path -LiteralPath $mario) {
        $entries += @{ Src = "src\game\run_mario.wang"; Out = "build\pack-mario"; Exe = "blackengine-mario.exe" }
    }

    $payload=@($inputs)+@($entries.Exe)+@('BlackEngine-Editor.exe','studio.ps1','pm/blackengine-PM.exe','pm/pm.html')
    foreach ($family in 'Sans','Serif') {
        $payload+=@("fonts/Noto${family}SC-Regular.ttf","fonts/OFL-Noto${family}SC.txt")
    }
    Assert-BeWindowsPayload $release $payload
    [pscustomobject]@{inputs=$inputs;entries=$entries;files=$payload}
}

function Add-BeWixNode([Xml.XmlElement]$Parent,[string]$Name,[hashtable]$Attributes) {
    $node=$Parent.OwnerDocument.CreateElement($Name,$Parent.NamespaceURI)
    foreach ($pair in $Attributes.GetEnumerator()) { $node.SetAttribute($pair.Key,[string]$pair.Value) }
    [void]$Parent.AppendChild($node)
    return $node
}

function New-BeWindowsInstallerSource($Plan,[string[]]$Files) {
    if (!$Plan.msi) { throw 'Installer authoring requires an MSI plan' }
    Assert-BeWindowsPayload $Plan $Files
    [xml]$doc=@'
<Wix xmlns="http://wixtoolset.org/schemas/v4/wxs">
  <Package Manufacturer="neko233-com" Compressed="yes">
    <MajorUpgrade AllowSameVersionUpgrades="yes" DowngradeErrorMessage="A newer BlackEngine Tools release is installed." />
    <MediaTemplate EmbedCab="yes" />
    <Icon Id="Studio.ico" SourceFile="$(var.Payload)\assets\branding\default\app.ico" />
    <Property Id="ARPPRODUCTICON" Value="Studio.ico" />
    <Property Id="BE_PWSH">
      <DirectorySearch Id="PwshDirectory" Path="[ProgramFiles64Folder]PowerShell\7" Depth="0">
        <FileSearch Id="PwshBinary" Name="pwsh.exe" />
      </DirectorySearch>
      <DirectorySearch Id="PwshStoreDirectory" Path="[LocalAppDataFolder]Microsoft\WindowsApps" Depth="0">
        <FileSearch Id="PwshStoreAlias" Name="pwsh.exe" />
      </DirectorySearch>
    </Property>
    <Launch Condition="Installed OR BE_PWSH" Message="Install PowerShell 7.7 or newer (Program Files\PowerShell\7 or Microsoft Store) first." />
    <StandardDirectory Id="LocalAppDataFolder">
      <Directory Id="Programs" Name="Programs">
        <Directory Id="INSTALLFOLDER" Name="BlackEngine" />
      </Directory>
    </StandardDirectory>
    <StandardDirectory Id="ProgramMenuFolder">
      <Component Id="StudioMenu" Guid="A266B4A1-F245-4D5A-A690-AFA33151E224">
        <Shortcut Id="StudioLink" Target="[BE_PWSH]"
                  Arguments="-NoProfile -File &quot;[#StudioLauncher]&quot;" WorkingDirectory="INSTALLFOLDER" Icon="Studio.ico" />
        <RegistryValue Root="HKCU" Key="Software\neko233\BlackEngineTools" Name="Menu" Type="integer" Value="1" KeyPath="yes" />
      </Component>
    </StandardDirectory>
    <Feature Id="Main" Title="BlackEngine Tools" Level="1">
      <ComponentRef Id="StudioMenu" />
    </Feature>
  </Package>
</Wix>
'@
    $pkg=$doc.DocumentElement.FirstChild
    $msi=$Plan.installer
    $pkg.SetAttribute('Name',$msi.name)
    $pkg.SetAttribute('Version',$msi.version)
    $pkg.SetAttribute('Scope',$msi.scope)
    $pkg.SetAttribute('UpgradeCode',$msi.upgradeCode)
    $doc.SelectSingleNode("//*[@Id='StudioLink']").SetAttribute('Name',$msi.shortcut)
    $feature=$doc.SelectSingleNode("//*[@Id='Main']")
    $dirs=@{''=$doc.SelectSingleNode("//*[@Id='INSTALLFOLDER']")}
    $components=@{}
    $index=0
    foreach ($rel in $Files) {
        $parts=$rel.Split('/')
        $path=''
        for ($i=0; $i -lt $parts.Count; $i++) {
            if ($i) {
                $parent=$dirs[$path]
                $path+='/'+$parts[$i-1]
                if (!$dirs.ContainsKey($path)) {
                    $dirs[$path]=Add-BeWixNode $parent 'Directory' @{Id="Dir$($dirs.Count)"; Name=$parts[$i-1]}
                }
            }
            if (!$components.ContainsKey($path)) {
                # One component per directory. A stable, product-scoped identity
                # and an HKCU key path keep upgrades independent of input order.
                $seed=$msi.upgradeCode+$path.ToLowerInvariant()
                $hash=[Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($seed))
                $guid=[Guid]::new([byte[]]$hash[0..15])
                $id='C'+$guid.ToString('N')
                $c=Add-BeWixNode $dirs[$path] 'Component' @{Id=$id; Guid=$guid.ToString('D')}
                $null=Add-BeWixNode $c 'RegistryValue' @{Root='HKCU'; Key='Software\neko233\BlackEngineTools'; Name=$id; Type='integer'; Value=1; KeyPath='yes'}
                $null=Add-BeWixNode $c 'RemoveFolder' @{Id="R$id"; On='uninstall'}
                $null=Add-BeWixNode $feature 'ComponentRef' @{Id=$id}
                $components[$path]=$c
            }
        }
        $index++
        $id=if ($rel -ceq $Plan.launcher) {'StudioLauncher'} else {"File$index"}
        $null=Add-BeWixNode $components[$path] 'File' @{Id=$id; Name=$parts[-1]; Source='$(var.Payload)\'+$rel.Replace('/','\')}
    }
    return $doc
}

function Publish-BeWindowsMsi($Plan,[string[]]$Files,[string]$Stage,[string]$Output,[string]$Wix) {
    $dir=[IO.Path]::GetDirectoryName($Output)
    $source=New-BeWindowsInstallerSource $Plan $Files
    $source.Save("$dir/tools.wxs")
    Invoke-BeProcess $Wix @('build','-arch','x64','-d',"Payload=$Stage",'-o',$Output,"$dir/tools.wxs") 600 | Out-Host
    Invoke-BeProcess $Wix @('msi','decompile','-o',"$dir/result.wxs",'-x',"$dir/expanded",$Output) 300 | Out-Host
    [xml]$readback=Get-Content -LiteralPath "$dir/result.wxs" -Raw
    $pkg=$readback.SelectSingleNode("//*[local-name()='Package']")
    $link=$readback.SelectSingleNode("//*[@Id='StudioLink']")
    if ($pkg.GetAttribute('Name') -cne $Plan.installer.name -or
        $pkg.GetAttribute('Scope') -cne $Plan.installer.scope -or
        $pkg.GetAttribute('Version') -cne $Plan.installer.version -or
        [guid]$pkg.GetAttribute('UpgradeCode') -ne [guid]$Plan.installer.upgradeCode -or
        $link.GetAttribute('Target') -cne '[BE_PWSH]' -or
        $link.GetAttribute('Arguments') -cne '-NoProfile -File "[#StudioLauncher]"' -or
        $link.GetAttribute('WorkingDirectory') -cne 'INSTALLFOLDER') { throw 'MSI identity or shortcut mismatch' }
    $items=@(Get-ChildItem -LiteralPath "$dir/expanded/File" -File -Force)
    if ($items.Count -ne $Files.Count) { throw 'Incomplete MSI payload' }
    foreach ($file in $source.SelectNodes("//*[local-name()='File']")) {
        $rel=$file.GetAttribute('Source').Substring('$(var.Payload)\'.Length)
        $copy=Join-Path "$dir/expanded/File" $file.GetAttribute('Id')
        if ((Get-FileHash -LiteralPath $copy).Hash -ne (Get-FileHash -LiteralPath "$Stage/$rel").Hash) {
            throw "MSI payload mismatch: $rel"
        }
    }
}
