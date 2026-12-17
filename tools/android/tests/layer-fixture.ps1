#requires -Version 7.5
param([Parameter(Mandatory)][string]$Fixture)
$ErrorActionPreference='Stop'
$root=(Resolve-Path "$PSScriptRoot/../../..").Path
$feed=[IO.Directory]::CreateDirectory("$Fixture/feed").FullName
function Read-Asset([string]$Id) {
    $row = @($rows | Where-Object { $_.StartsWith("A:$($Id):") })
    if ($row.Count -ne 1) { throw "Expected exactly one $Id" }
    $hash = $row[0].Split(':')[4]
    if ($hash -cnotmatch '\A[0-9a-f]{64}\z') { throw 'Fixture expects a one-chunk asset' }
    return ,([IO.File]::ReadAllBytes("$feed/$hash.bechunk"))
}
function Add-Asset([byte[]]$Data) {
    $id = [Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($Data))
    [IO.File]::WriteAllBytes("$feed/$id.bechunk",$Data)
    return "$($Data.Length):$id"
}
function Sign-Catalog([string]$Name, [int]$Version, [string[]]$Lines) {
    $bytes=[Text.Encoding]::ASCII.GetBytes(($Lines -join [char]10))
    $hash=[Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($bytes))
    $message="BE4:$($Version):$hash"
    $sig=$signer.SignData([Text.Encoding]::ASCII.GetBytes($message),'SHA256',[Security.Cryptography.DSASignatureFormat]::IeeeP1363FixedFieldConcatenation)
    [IO.File]::WriteAllBytes("$feed/$hash.becat",$bytes)
    [IO.File]::WriteAllText("$Fixture/$Name.txt",$message + ':' + [Convert]::ToBase64String($sig))
}
$signer=[Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
try {
    [IO.File]::WriteAllBytes("$Fixture/public.der",$signer.ExportSubjectPublicKeyInfo())
    & "$root/tools/publish-bundle.ps1" -Graph "$root/assets/layers.graph.json" -Version 1 -Signer $signer `
        -OutDir $feed -CookCache "$Fixture/cache"
    $rows = Get-Content (Get-ChildItem "$feed/*.becat").FullName
    Copy-Item "$feed/bundle.txt" "$Fixture/main.txt"
    $night = $rows -creplace '^BPK2:10000:main$','BPK2:10000:night'
    Sign-Catalog 'night' 2 $night
    $warm = Read-Asset 'warm'
    $cool = Read-Asset 'cool'
    $mesh = Read-Asset 'courtyard'
    [IO.File]::WriteAllBytes("$Fixture/scene.bemesh",$mesh)
    [IO.File]::WriteAllBytes("$Fixture/warm.betex",$warm)
    [IO.File]::WriteAllBytes("$Fixture/cool.betex",$cool)
    # The real publisher rejects these payloads. Re-sign them here to force independent host validation.
    & "$root/tools/cook-texture.ps1" -OutFile "$Fixture/one.betex"
    $single = Add-Asset ([IO.File]::ReadAllBytes("$Fixture/one.betex"))
    Sign-Catalog 'mismatch' 3 ($night -creplace '^A:cool:BE3:.*$',"A:cool:BE3:$single")
    $legacy = @('BPK1:10000')
    foreach ($id in 'sunset','courtyard') {
        $legacy += ($rows | Where-Object { $_.StartsWith("A:$($id):") }) -creplace "^A:$($id):",''
    }
    $legacy += "BE3:$single"
    Sign-Catalog 'fixed' 3 $legacy
    $cool[8] = 1
    $bad = Add-Asset $cool
    Sign-Catalog 'malformed' 3 ($night -creplace '^A:cool:BE3:.*$',"A:cool:BE3:$bad")
    [BitConverter]::GetBytes([single]1).CopyTo($mesh,31 * 4)
    $split = Add-Asset $mesh
    Sign-Catalog 'mixed' 3 ($night -creplace '^A:courtyard:BE2:.*$',"A:courtyard:BE2:$split")
} finally { $signer.Dispose() }
