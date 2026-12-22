#requires -Version 7.7
. "$PSScriptRoot/desktop-distribution.ps1"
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

# Preserve explicit opt-outs without overriding the shared Full defaults.
function Get-BeWindowsAppOverrides([Collections.IDictionary]$Options) {
    $selected=@{}
    foreach ($key in 'WithModel','WithDownloader') {
        if ($key -in $Options.Keys) { $selected[$key]=[bool]$Options[$key] }
    }
    $selected
}

function Get-BeWindowsReleasePlan {
    param([Parameter(Mandatory)][string]$Version,[switch]$Msi,[switch]$WithDownloader,[switch]$WithModel)
    if ($Version -cnotmatch '\A[0-9]+(\.[0-9]+){2}(-[a-zA-Z0-9.-]+)?\z') { throw "Invalid version: $Version" }
    $selection=Get-BeWindowsAppOverrides $PSBoundParameters
    $desktop=Get-BeDesktopPlan -Target windows-x64 -Profile Full @selection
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
        artifact="dist/$name.$kind"; checksum='dist/SHA256SUMS.txt'; launcher=$desktop.launcher
        installer=$installer
        inputs=$desktop.inputs
        required=$desktop.files
        target=$desktop.target
        profile=$desktop.profile
        withDownloader=$desktop.withDownloader
        withModel=$desktop.withModel
        release=$desktop.release
    }
}

function Assert-BeWindowsPayload($Plan,[string[]]$Files) {
    $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($rel in $Files) {
        if ($rel -match '(^|/)(\.{1,2}|\.git|)(/|$)|[\x00-\x1f:\\*?"<>|]|[. ](/|$)|\$\(|!\(' -or
            $rel -match '^(build|dist|\.wang-tmp)/|\.(msi|pfx|p12|key)$' -or $rel -cnotin $Plan.required -or !$seen.Add($rel)) {
            throw "Unsafe or duplicate release path: $rel"
        }
    }
    foreach ($rel in $Plan.required) {
        if ($rel -cnotin $Files) { throw "Missing release input: $rel" }
    }
}

function Get-BeWindowsPayload($release,[string]$root) {
    Assert-BeWindowsPayload $release $release.required
    foreach ($name in $release.inputs) {
        Assert-BeRuntimePath "$root/$name"
        if (![IO.File]::Exists("$root/$name")) {throw "Missing release input: $name"}
    }
    [pscustomobject]@{inputs=$release.inputs;files=$release.required}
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
    <StandardDirectory Id="LocalAppDataFolder">
      <Directory Id="Programs" Name="Programs">
        <Directory Id="INSTALLFOLDER" Name="BlackEngine" />
      </Directory>
    </StandardDirectory>
    <StandardDirectory Id="ProgramMenuFolder">
      <Component Id="StudioMenu" Guid="A266B4A1-F245-4D5A-A690-AFA33151E224">
        <Shortcut Id="StudioLink" Target="[#StudioLauncher]" WorkingDirectory="INSTALLFOLDER" Icon="Studio.ico" />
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
        $link.GetAttribute('Target') -cne '[#StudioLauncher]' -or
        $link.GetAttribute('Arguments') -or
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
