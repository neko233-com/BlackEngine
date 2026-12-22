#requires -Version 7.7
# Exercise the user-facing command. No image viewer, GPU or installed SDK.
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/guard.ps1"
$be="$PSScriptRoot/../tools/be.ps1"
$run=New-BeRunCache
try {
    $base=[IO.Directory]::CreateDirectory("$($run.FullName)/纹理 inputs").FullName
    # Wang png.encode_rgba8. The two 2x1 images have identical red and green
    # pixels with alpha [128,127] (BC1 cutoff) and [255,255], respectively.
    $alpha="$base/alpha.png"
    $opaque="$base/opaque.png"
    [IO.File]::WriteAllBytes($alpha,[Convert]::FromHexString('89504e470d0a1a0a0000000d4948445200000002000000010806000000f4227f8a00000014494441547801010900f6ff00ff00008000ff007f0dfd02fe63322d970000000049454e44ae426082'))
    [IO.File]::WriteAllBytes($opaque,[Convert]::FromHexString('89504e470d0a1a0a0000000d4948445200000002000000010806000000f4227f8a00000014494441547801010900f6ff00ff0000ff00ff00ff10f803fdd964bc530000000049454e44ae426082'))
    function Test-BeTextureCase([string]$InputFile,[string]$Codec,[int]$Internal,[int]$Block) {
        $dest="$base/$Internal.ktx"
        $result=& $be cui texture $InputFile $Codec $dest | ConvertFrom-Json
        if($LASTEXITCODE -ne 0 -or !$result.ok){throw "Texture command rejected $Codec $($result.reason)"}
        $b=[IO.File]::ReadAllBytes($dest)
        $baseFormat=if($Internal -eq 0x9274){0x1907}else{0x1908}
        if ($result.width -ne 2 -or $result.height -ne 1 -or $result.levels -ne 2 -or
            $result.bytes -ne 100+2*$Block -or $result.sha256 -cne (Get-BeSha256File $dest).ToLowerInvariant() -or
            [BitConverter]::ToUInt32($b,28) -ne $Internal -or [BitConverter]::ToUInt32($b,32) -ne $baseFormat -or
            [BitConverter]::ToUInt32($b,92) -ne $Block -or [BitConverter]::ToUInt32($b,96+$Block) -ne $Block) {
            throw "Incorrect KTX output for $Internal"
        }
        if ($Codec -ceq 'bc1' -and [Convert]::ToHexString($b,96,8) -cne '00F800F8FCFCFCFC') {
            throw 'BC1 must retain red at 128 and mark green at 127 transparent'
        }
    }
    Test-BeTextureCase $alpha bc1 0x83f1 8
    Test-BeTextureCase $alpha etc2 0x9278 16
    Test-BeTextureCase $opaque etc2 0x9274 8
    Test-BeTextureCase $alpha bc7 0x8e8c 16
    Test-BeTextureCase $alpha astc 0x93b0 16
    $prior="$base/$(0x83f1).ktx"
    $hash=Get-BeSha256File $prior
    $repeat=& $be cui texture $opaque bc1 $prior | ConvertFrom-Json
    if ($LASTEXITCODE -ne 1 -or $repeat.ok -or (Get-BeSha256File $prior) -cne $hash){throw 'Replaced existing output'}
    # Keep a valid IHDR. Wang must reject a broken IEND checksum before writing.
    $bad=[IO.File]::ReadAllBytes($alpha)
    $bad[-1]=0
    [IO.File]::WriteAllBytes($alpha,$bad)
    $invalid=& $be cui texture $alpha etc2 "$base/invalid.ktx" | ConvertFrom-Json
    if ($LASTEXITCODE -ne 1 -or $invalid.ok -or $invalid.reason -cne 'png_crc' -or [IO.Path]::Exists("$base/invalid.ktx")){throw 'Expected PNG CRC rejection'}
    [ordered]@{ok=$true;layouts=5;levels=2;rejected=2}|ConvertTo-Json -Compress
} finally {Close-BeRunCache $run}
