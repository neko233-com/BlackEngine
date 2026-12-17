#requires -Version 7.5
# Same ephemeral P-256 key, same assets, different signature domains.
param([Parameter(Mandatory)][string]$OutDir)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
$garden="$root/dist/projects/com.neko233.samples.garden/web"
$islands="$root/dist/projects/com.neko233.samples.islands/web"
$stage=Get-Item -LiteralPath $OutDir -Force
if (!$stage.PSIsContainer -or $stage.LinkType -or (Get-ChildItem -LiteralPath $OutDir -Force)) {throw 'Use an empty test folder'}
$OutDir=$stage.FullName
$night="$OutDir/night.betex"
& "$root/tools/cook-texture.ps1" -Texture "$root/build/garden/assets/sprites-night.png" -OutFile $night
function Feed([string]$Name,[string]$Domain,[int]$Version,[switch]$Island,[switch]$Changed) {
    $params=@{Signer=$key;Version=$Version;OutDir="$OutDir/$Name"}
    if ($Domain) {$params.ApplicationId="com.neko233.samples.$Domain"}
    $rgb=$Changed ? '174237' : '426437'
    $texture=$Changed ? $night : "$garden/base.betex"
    if ($Island) {
        & "$root/tools/publish-bundle.ps1" @params -Rgb $rgb -Mesh "$islands/base.bemesh" -Texture "$islands/base.betex" -Audio "$islands/base.beaudio"
    } else {
        & "$root/tools/publish-bundle.ps1" @params -Rgb $rgb -Mesh "$garden/base.bemesh" -Texture $texture -Audio "$garden/base.beaudio"
    }
    # Independent BE2 must be standalone, so use the same single-layer scene across IDs.
    & "$root/tools/publish-player.ps1" @params -Rgb $rgb
    & "$root/tools/publish-player.ps1" @params -Mesh "$garden/base.bemesh"
    & "$root/tools/publish-player.ps1" @params -Texture $texture
    & "$root/tools/publish-player.ps1" @params -Audio "$garden/base.beaudio"
}
$key=[Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
try {
    [IO.File]::WriteAllBytes("$OutDir/public.der",$key.ExportSubjectPublicKeyInfo())
    Feed garden garden 17
    Feed islands islands 4 -Island
    Feed rollback garden 16
    Feed foreign islands 99
    Feed legacy '' 100
    Feed wrongNext islands 18 -Changed
    Feed unscopedNext '' 18 -Changed
    Feed next garden 18 -Changed
} finally { $key.Dispose() }
