#requires -Version 7.5
# Synthetic, isolated sources. Only a public key and signed, data-only releases leave this process.
param([Parameter(Mandatory)][string]$Fixture)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot/../../..").Path
$scene = Get-Content -LiteralPath "$root/assets/player.scene.json" -Raw | ConvertFrom-Json
$scene.nodes = $scene.nodes[0..2]
$scene.nodes[2].mesh = 'cube'
$scene.nodes[2].rgb = 'A661EE'
$scene | ConvertTo-Json -Depth 8 | Set-Content "$Fixture/modified.json" -Encoding utf8NoBOM
& "$root/tools/cook-scene.ps1" -OutFile "$Fixture/default.bemesh"
& "$root/tools/cook-scene.ps1" -Scene "$Fixture/modified.json" -OutFile "$Fixture/modified.bemesh"
& "$root/tools/cook-texture.ps1" -OutFile "$Fixture/base.betex"
# 262144-byte chunk plus 12-byte remainder, visibly different from the baseline.
$tex = [IO.BinaryWriter]::new([IO.File]::Create("$Fixture/detail.betex"))
try {
    $tex.Write([Text.Encoding]::ASCII.GetBytes('BTX1'))
    $tex.Write([int]256)
    $tex.Write([int]256)
    $dark = [byte[]](18,40,60,255)
    $light = [byte[]](255,255,255,0)
    for ($y=0; $y -lt 256; $y++) {
        for ($x=0; $x -lt 256; $x++) {
            if ((($x -shr 6) + ($y -shr 6)) % 2) { $tex.Write($dark) } else { $tex.Write($light) }
        }
    }
} finally { $tex.Dispose() }
& "$PSScriptRoot/audio-fixture.ps1" -Fixture $Fixture
$signer = [Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
try {
    [IO.File]::WriteAllBytes("$Fixture/public.der",$signer.ExportSubjectPublicKeyInfo())
    $base = @{Signer=$signer; Mesh="$Fixture/default.bemesh"; Texture="$Fixture/base.betex"}
    $other = @{Signer=$signer; Mesh="$Fixture/modified.bemesh"; Texture="$Fixture/detail.betex"}
    $publish = "$root/tools/publish-bundle.ps1"
    & $publish @base -Version 1 -Rgb 'B0FF55' -OutDir "$Fixture/v1"
    & $publish @other -Audio "$Fixture/sound.beaudio" -Version 2 -Rgb '2CE3FF' -OutDir "$Fixture/v2"
    & $publish @base -Version 2 -Rgb 'ABCDEF' -OutDir "$Fixture/conflict"
    & $publish @other -Version 3 -Rgb 'AABBCC' -OutDir "$Fixture/broken"
    & $publish @other -Version 4 -Rgb '442200' -OutDir "$Fixture/held" -Rollout 0
    & $publish @base -Version 5 -Rgb 'B0FF55' -OutDir "$Fixture/rollback"
    # Authenticate a malformed bank independently of the publisher (which rejects bad PCM).
    $bad = [IO.File]::ReadAllBytes("$Fixture/base.beaudio")
    $bad[12] = 2 # first cue must be 1
    $hash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bad)).ToLowerInvariant()
    $catalog = Get-Content (Get-ChildItem "$Fixture/v1" -Filter '*.becat').FullName -Raw
    $bytes = [Text.Encoding]::ASCII.GetBytes($catalog + [char]10 + "BE5:$($bad.Length):$hash")
    $cat = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes)).ToLowerInvariant()
    $signed = "BE4:3:$cat"
    $sig = $signer.SignData([Text.Encoding]::ASCII.GetBytes($signed),'SHA256',[Security.Cryptography.DSASignatureFormat]::IeeeP1363FixedFieldConcatenation)
    $malformed = [IO.Directory]::CreateDirectory("$Fixture/malformed").FullName
    Copy-Item "$Fixture/v1/*.bechunk" $malformed
    [IO.File]::WriteAllBytes("$malformed/$hash.bechunk",$bad)
    [IO.File]::WriteAllBytes("$malformed/$cat.becat",$bytes)
    [IO.File]::WriteAllText("$malformed/bundle.txt",$signed + ':' + [Convert]::ToBase64String($sig))
} finally { $signer.Dispose() }
$bad = Get-ChildItem -LiteralPath "$Fixture/broken" -Filter '*.bechunk' | Where-Object Length -eq 3
[IO.File]::WriteAllBytes($bad.FullName,[byte[]](0,1,2))
