#requires -Version 7.4
# Pass a P-256 signing handle from the local key store. No private key export.
using namespace System.Security.Cryptography
param(
    [Parameter(Mandatory)][ECDsa]$Signer,
    [string]$ApplicationId,
    [Parameter(Mandatory)][ValidateRange(1,2147483647)][int]$Version,
    [Parameter(Mandatory,ParameterSetName="Scene")][string]$Mesh,
    [Parameter(Mandatory,ParameterSetName="Detail")][string]$Texture,
    [Parameter(Mandatory,ParameterSetName="Sound")][string]$Audio,
    [Parameter(Mandatory,ParameterSetName="Color")][ValidatePattern('\A[0-9A-Fa-f]{6}\z')][string]$Rgb,
    [Parameter(Mandatory)][string]$OutDir
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/player-boundary.ps1"
foreach ($path in $Mesh,$Texture,$Audio) { Assert-BePlayerInput $path }
$signatureDomain = ''
if ($PSBoundParameters.ContainsKey('ApplicationId')) {
    $null = & "$PSScriptRoot/player-identity.ps1" -ApplicationId $ApplicationId
    $signatureDomain = "BEP1:${ApplicationId}:"
}
if ($Signer.ExportParameters($false).Curve.Oid.Value -ne '1.2.840.10045.3.1.7') { throw 'Expected P-256' }
$dir = [IO.Directory]::CreateDirectory($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutDir)).FullName
$lock = [IO.File]::Open((Join-Path $dir '.publish.lock'), 'OpenOrCreate', 'Write', 'None')
try {
    $kind, $index, $suffix = if ($Audio) { "BE5","audio.txt","beaudio" } elseif ($Texture) { "BE3","texture.txt","betex" } elseif ($Mesh) { "BE2","scene.txt","bemesh" } else { "BE1","manifest.txt","rgb" }
    $file = Join-Path $dir $index
    if ([IO.File]::Exists($file)) {
        if ([IO.FileInfo]::new($file).Length -gt 192) { throw 'Invalid prior manifest' }
        $previous = [Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($file))
        if ($previous -cnotmatch '\A(BE[1235]:([1-9][0-9]{0,9}):[a-f0-9]{64}):([A-Za-z0-9+/]{86}==)\z' -or
            !$previous.StartsWith($kind+':',[StringComparison]::Ordinal) -or [long]$Matches[2] -gt 2147483647) { throw 'Invalid prior manifest' }
        $sig = [Convert]::FromBase64String($Matches[3])
        if ([Convert]::ToBase64String($sig) -cne $Matches[3] -or
            !$Signer.VerifyData([Text.Encoding]::ASCII.GetBytes($signatureDomain+$Matches[1]), $sig, [HashAlgorithmName]::SHA256, [DSASignatureFormat]::IeeeP1363FixedFieldConcatenation)) { throw 'Release key mismatch' }
        if ([long]$Matches[2] -ge $Version) { throw 'Version must increase in the same channel' }
    }
    $bytes = if ($Audio) {
        $info = Get-Item -LiteralPath $Audio
        if ($info.Length -lt 24 -or $info.Length -gt 6291456) { throw 'Invalid audio size' }
        ,([IO.File]::ReadAllBytes($info.FullName))
    } elseif ($Texture) {
        $info = Get-Item -LiteralPath $Texture
        if ($info.Length -lt 16 -or $info.Length -gt 16777228) { throw 'Invalid texture size' }
        ,([IO.File]::ReadAllBytes($info.FullName))
    } elseif ($Mesh) {
        $info = Get-Item -LiteralPath $Mesh
        if ($info.Length -lt 216 -or $info.Length -gt 8650836 -or ($info.Length - 84) % 132) { throw "Invalid scene size" }
        ,([IO.File]::ReadAllBytes($info.FullName))
    } else { ,([Convert]::FromHexString($Rgb)) }
    & "$PSScriptRoot/update-player.ps1" -ValidatePayload $bytes -Scene:([bool]$Mesh) -Texture:([bool]$Texture) -Audio:([bool]$Audio) -Independent
    $hash = [Convert]::ToHexString([SHA256]::HashData($bytes)).ToLowerInvariant()
    $message = "${kind}:${Version}:$hash"
    $signature = $Signer.SignData([Text.Encoding]::ASCII.GetBytes($signatureDomain+$message), [HashAlgorithmName]::SHA256, [DSASignatureFormat]::IeeeP1363FixedFieldConcatenation)
    $temp = Join-Path $dir ([IO.Path]::GetRandomFileName())
    [IO.File]::WriteAllBytes($temp, $bytes)
    [IO.File]::Move($temp, (Join-Path $dir "$hash.$suffix"), $true)
    [IO.File]::WriteAllText($temp, "${message}:$([Convert]::ToBase64String($signature))")
    [IO.File]::Move($temp, $file, $true)
    "Published $message"
} finally {
    $lock.Dispose()
}
