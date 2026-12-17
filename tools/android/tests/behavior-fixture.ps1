#requires -Version 7.5
param([Parameter(Mandatory)][string]$Fixture)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot/../../..").Path
$feed = [IO.Directory]::CreateDirectory("$Fixture/feed").FullName
$independent = [IO.Directory]::CreateDirectory("$Fixture/single").FullName
function Hash([byte[]]$Bytes) {
    return [Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($Bytes))
}
function Write-Signed([string]$Path,[string]$Message) {
    $sig=$signer.SignData([Text.Encoding]::ASCII.GetBytes($Message),'SHA256',[Security.Cryptography.DSASignatureFormat]::IeeeP1363FixedFieldConcatenation)
    [IO.File]::WriteAllText($Path,$Message + ':' + [Convert]::ToBase64String($sig))
}
function Write-Catalog([string]$Name,[int]$Version,[string[]]$Rows) {
    $bytes=[Text.Encoding]::ASCII.GetBytes(($Rows -join [char]10))
    $digest=Hash $bytes
    [IO.File]::WriteAllBytes("$feed/$digest.becat",$bytes)
    Write-Signed "$feed/$Name.txt" "BE4:$($Version):$digest"
}
function Write-Single([string]$Name,[int]$Version,[byte[]]$Mesh) {
    $digest=Hash $Mesh
    [IO.File]::WriteAllBytes("$independent/$digest.bemesh",$Mesh)
    Write-Signed "$independent/$Name.txt" "BE2:$($Version):$digest"
}
function Read-Scene([string]$Id) {
    $row = $rows | Where-Object { $_.StartsWith("A:$($Id):BE2:") }
    $digest = $row.Split(':')[4]
    if ($digest -cnotmatch '\A[0-9a-f]{64}\z') { throw 'Expected one scene chunk' }
    return ,([IO.File]::ReadAllBytes("$feed/$digest.bechunk"))
}
function Single-Layer([byte[]]$Mesh) {
    $single = $Mesh.Clone()
    for ($i=130; $i -lt $single.Length/4; $i+=11) {
        if ([BitConverter]::ToSingle($single,4*$i) -eq 264) {
            [BitConverter]::GetBytes([single]260).CopyTo($single,4*$i)
        }
    }
    & "$root/tools/update-player.ps1" -Scene -Independent -ValidatePayload $single
    return ,$single
}
$signer=[Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
try {
    [IO.File]::WriteAllBytes("$Fixture/public.der",$signer.ExportSubjectPublicKeyInfo())
    & "$root/tools/publish-bundle.ps1" -Graph "$root/assets/behavior.graph.json" -Version 1 -Signer $signer `
        -OutDir $feed -CookCache "$Fixture/cache"
    $rows = Get-Content (Get-ChildItem "$feed/*.becat").FullName
    Copy-Item "$feed/bundle.txt" "$feed/main.txt"
    $main = Read-Scene 'arena'
    $night = Read-Scene 'alternate'
    [IO.File]::WriteAllBytes("$Fixture/main.bemesh",$main)
    [IO.File]::WriteAllBytes("$Fixture/night.bemesh",$night)
    $next = $rows -creplace '^BPK2:10000:main$','BPK2:10000:night'
    Write-Catalog 'night' 2 $next
    $singleMain = Single-Layer $main
    $singleNight = Single-Layer $night
    Write-Single 'main' 1 $singleMain
    Write-Single 'night' 2 $singleNight
    $cases = @{target=@(33,99);padding=@(51,1);deadline=@(44,0)}
    foreach ($case in $cases.GetEnumerator()) {
        $bad = $night.Clone()
        $badSingle = $singleNight.Clone()
        $word = [BitConverter]::GetBytes([single]$case.Value[1])
        $word.CopyTo($bad,$case.Value[0]*4)
        $word.CopyTo($badSingle,$case.Value[0]*4)
        $digest = Hash $bad
        [IO.File]::WriteAllBytes("$feed/$digest.bechunk",$bad)
        Write-Catalog $case.Key 3 ($next -creplace '^A:alternate:BE2:.*$',"A:alternate:BE2:$($bad.Length):$digest")
        Write-Single $case.Key 3 $badSingle
    }
    & "$root/tools/cook-audio.ps1" -OutFile "$Fixture/base.beaudio"
    & "$root/tools/cook-texture.ps1" -OutFile "$Fixture/base.betex"
    & "$root/tools/publish-player.ps1" -Signer $signer -Version 1 -Rgb '519AF0' -OutDir $independent
    & "$root/tools/publish-player.ps1" -Signer $signer -Version 1 -Texture "$Fixture/base.betex" -OutDir $independent
    & "$root/tools/publish-player.ps1" -Signer $signer -Version 1 -Audio "$Fixture/base.beaudio" -OutDir $independent
} finally { $signer.Dispose() }
