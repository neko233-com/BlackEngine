# MSI identity is derived from the persisted application ID only. Changing
# a title, project path, version or build must not create another product.
function Get-PlayerGuid([string]$Id,[string]$Role) {
    $data=[Text.Encoding]::ASCII.GetBytes("BlackEngine/Windows/MSI/v1/$Id/$Role")
    $hash=[Security.Cryptography.SHA256]::HashData($data)
    # UUIDv8: namespace-specific SHA-256, RFC variant, network byte order.
    $hash[6]=($hash[6] -band 15) -bor 128
    $hash[8]=($hash[8] -band 63) -bor 128
    return [guid]::ParseExact([Convert]::ToHexString($hash,0,16),'N').ToString('D').ToUpperInvariant()
}
function Get-PlayerLayout([System.Collections.IDictionary]$Identity) {
    if (!$Identity) {
        return [ordered]@{
            Install='BlackEngine Player'; Cache='BlackEngine/Player'; Link='BlackEngine Player.lnk'
            Registry='Software\neko233\BlackEnginePlayer'; Evidence='build/windows'
        }
    }
    $meta=& "$PSScriptRoot/../player-identity.ps1" -Identity $Identity
    $id=$meta.applicationId
    # MSI / WiX and shortcut filenames have different escape rules. Keep
    # punctuation unambiguous and always include the full unique ID.
    $safe=($meta.title -replace '[^\p{L}\p{Nd} _-]+',' ').Trim()
    if (!$safe) { $safe='Game' }
    $link=$safe.Substring(0,[Math]::Min(36,$safe.Length)).Trim()
    return [ordered]@{
        Id=$id; Title=$meta.title; Version=$meta.version; Build=$meta.build
        Display="$safe ($id)"; Link="$link ($id).lnk"; Upgrade=(Get-PlayerGuid $id 'upgrade')
        Install="BlackEngine\Apps\$id"; Cache="BlackEngine/Games/$id/BEP1"
        Registry="Software\neko233\BlackEngine\Apps\$id"
        Evidence="build/windows/projects/$id/$($meta.version)-$($meta.build)"
    }
}
function Write-PlayerPackage([System.Collections.IDictionary]$Layout,[string]$Path) {
    # Only mutate a local copy. The engine sample retains its historical
    # component IDs, upgrade code and file layout byte-for-byte.
    [xml]$doc=[IO.File]::ReadAllText("$PSScriptRoot/player.wxs")
    $package=$doc.Wix.Package
    $package.SetAttribute('Name',$Layout.Display)
    $package.SetAttribute('Codepage','65001')
    $package.SetAttribute('UpgradeCode',$Layout.Upgrade)
    $package.Feature.SetAttribute('Title',$Layout.Display)
    $package.MajorUpgrade.SetAttribute('DowngradeErrorMessage','A newer version of this game is installed.')
    $folder=$doc.SelectSingleNode("//*[@Id='INSTALLFOLDER']")
    $parent=$folder.ParentNode
    foreach ($part in 'BlackEngine','Apps') {
        $child=$doc.CreateElement('Directory',$package.NamespaceURI)
        $child.SetAttribute('Id',"Dir$part")
        $child.SetAttribute('Name',$part)
        $parent=$parent.AppendChild($child)
    }
    [void]$parent.AppendChild($folder)
    $folder.SetAttribute('Name',$Layout.Id)
    foreach ($item in $doc.GetElementsByTagName('Component')) {
        $item.SetAttribute('Guid',(Get-PlayerGuid $Layout.Id $item.GetAttribute('Id')))
    }
    $player=$doc.SelectSingleNode("//*[@Id='Player']")
    foreach ($field in 'Id','Version','Build') {
        $value=$doc.CreateElement('RegistryValue',$package.NamespaceURI)
        $value.SetAttribute('Root','HKCU')
        $value.SetAttribute('Name',$field)
        $value.SetAttribute('Type','string')
        $value.SetAttribute('Value',[string]$Layout[$field])
        [void]$player.AppendChild($value)
    }
    foreach ($item in $doc.GetElementsByTagName('RegistryValue')) {
        $item.SetAttribute('Key',$Layout.Registry)
    }
    $shortcut=$doc.SelectSingleNode("//*[@Id='PlayerLink']")
    $shortcut.SetAttribute('Name',[IO.Path]::GetFileNameWithoutExtension($Layout.Link))
    $doc.Save($Path)
}
