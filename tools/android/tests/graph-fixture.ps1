#requires -Version 7.5
# A separate signer is necessary for deliberately malformed catalogs and exact boundary tests.
param([Parameter(Mandatory)][string]$Fixture)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot/../../..").Path
$chunks = [IO.Directory]::CreateDirectory("$Fixture/chunks").FullName
& "$root/tools/cook-scene.ps1" -OutFile "$Fixture/base.bemesh"
& "$root/tools/cook-texture.ps1" -OutFile "$Fixture/base.betex"
& "$root/tools/cook-audio.ps1" -OutFile "$Fixture/base.beaudio"
function Add-Chunk([byte[]]$Data) {
    if ($Data.Length -gt 262144) { throw 'This fixture expects single chunk inputs' }
    $hash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($Data)).ToLowerInvariant()
    [IO.File]::WriteAllBytes("$chunks/$hash.bechunk", $Data)
    return "$($Data.Length):$hash"
}
function Sign-TestRoot([string]$Name, [int]$Version, [string]$Catalog) {
    $dir = [IO.Directory]::CreateDirectory("$Fixture/$Name").FullName
    $bytes = [Text.Encoding]::ASCII.GetBytes($Catalog)
    $hash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes)).ToLowerInvariant()
    $message = "BE4:$($Version):$hash"
    $signature = $signer.SignData([Text.Encoding]::ASCII.GetBytes($message),'SHA256',[Security.Cryptography.DSASignatureFormat]::IeeeP1363FixedFieldConcatenation)
    [IO.File]::WriteAllBytes("$dir/$hash.becat",$bytes)
    [IO.File]::WriteAllText("$dir/bundle.txt",$message + ':' + [Convert]::ToBase64String($signature))
}
$sunset = Add-Chunk ([Convert]::FromHexString('F45B40'))
$moon = Add-Chunk ([Convert]::FromHexString('3B91FF'))
$mesh = Add-Chunk ([IO.File]::ReadAllBytes("$Fixture/base.bemesh"))
$texture = Add-Chunk ([IO.File]::ReadAllBytes("$Fixture/base.betex"))
$audio = Add-Chunk ([IO.File]::ReadAllBytes("$Fixture/base.beaudio"))
$graph = @(
    'BPK2:10000:main'
    "A:sunset:BE1:$sunset"
    "A:courtyard:BE2:$mesh"
    'P:left:courtyard'
    "A:tile:BE3:$texture"
    'P:right:courtyard,tile'
    'P:world:left,right'
    "A:moonlight:BE1:$moon"
    'P:quiet:world,sunset'

    "A:cues:BE5:$audio"
    'P:main:quiet,cues'
    'P:night:world,moonlight,cues'
    # Unselected valid partial packages and aliases push active.bpk past the BPK1 limit.
    foreach ($n in 0..109) { "A:alias$($n):BE1:$sunset" }
) -join [char]10
$next = $graph.Replace('10000:main','10000:night').Replace('quiet:world,sunset','quiet:world,moonlight')
$signer = [Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
try {
    [IO.File]::WriteAllBytes("$Fixture/public.der",$signer.ExportSubjectPublicKeyInfo())
    & "$root/tools/publish-bundle.ps1" -Graph "$root/assets/player.graph.json" -Version 1 -Signer $signer `
        -OutDir "$Fixture/editor" -CookCache "$Fixture/cooked"
    Sign-TestRoot 'v1' 1 $graph
    Sign-TestRoot 'v2' 2 $next
    Sign-TestRoot 'missing' 3 $next.Replace('quiet','other')
    Sign-TestRoot 'malformed' 3 ($next + [char]10 + 'P:unused:ghost')
    Sign-TestRoot 'conflict' 2 $graph
    Sign-TestRoot 'legacy' 3 (@('BPK1:10000',"BE1:$sunset","BE2:$mesh","BE3:$texture") -join [char]10)
    Sign-TestRoot 'held' 4 $graph.Replace('10000:main','0:main')
} finally { $signer.Dispose() }
