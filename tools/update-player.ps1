#requires -Version 7.4
using namespace System.Security.Cryptography
[CmdletBinding(DefaultParameterSetName='Remote')]
param(
    [Parameter(Mandatory,ParameterSetName='Remote')][uri]$UpdateUrl,
    [Parameter(Mandatory,ParameterSetName='Local')][string]$SourceDir,
    [Parameter(Mandatory,ParameterSetName='Offline')][switch]$Offline,
    [Parameter(Mandatory,ParameterSetName='Local')]
    [Parameter(Mandatory,ParameterSetName='Offline')]
    [Parameter(Mandatory,ParameterSetName='Remote')][string]$PublicKey,
    # Publisher preflight only. This path cannot access the player cache.
    [Parameter(Mandatory,ParameterSetName='Check')][byte[]]$ValidatePayload,
    [Parameter(ParameterSetName='Check')][byte[]]$PairedTexture,
    [Parameter(ParameterSetName='Check')][ref]$LayerCount,
    [Parameter(ParameterSetName='Check')][string]$EmbeddedPlatform,
    [Parameter(ParameterSetName='Check')][switch]$Independent,
    [Parameter(ParameterSetName='Check')][switch]$WideEmbeddedPng,
    [switch]$Scene,
    [switch]$Texture,
    [switch]$Sprites,
    [string]$ApplicationId,
    [switch]$Audio,
    [string]$Cache = (Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'BlackEngine/Player')
)
$ErrorActionPreference = 'Stop'
# The Windows packer pins this literal in the two standalone installed tools.
$boundApplicationId = ''
$signatureDomain = ''
if ($boundApplicationId -or $PSBoundParameters.ContainsKey('ApplicationId')) {
    if ($boundApplicationId) {
        if ($PSBoundParameters.ContainsKey('ApplicationId') -and
            ![string]::Equals($ApplicationId,$boundApplicationId,[StringComparison]::Ordinal)) { throw 'Installed applicationId mismatch' }
        $ApplicationId = $boundApplicationId
    }
    if ($ApplicationId.Length -gt 96 -or $ApplicationId -cnotmatch '\A[a-z][a-z0-9]{0,31}(?:\.[a-z][a-z0-9]{0,31}){2,}\z' -or
        $ApplicationId -cmatch '\A(?:aux|con|prn|nul|com[1-9]|lpt[1-9]|android)\.' -or
        $ApplicationId -cin 'com.neko233.blackengine.game','com.neko233.blackengine.player') { throw 'Invalid applicationId' }
    $signatureDomain = "BEP1:${ApplicationId}:"
    if (!$boundApplicationId -and !$PSBoundParameters.ContainsKey('Cache')) {
        $Cache = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) "BlackEngine/Games/$ApplicationId/BEP1"
    }
}
$independentFeed = $Independent -or $PSCmdlet.ParameterSetName -ne 'Check'
if ($PSBoundParameters.ContainsKey('PairedTexture') -and (!$Scene -or !$PairedTexture -or $Independent)) {
    throw 'PairedTexture requires a nonempty texture and a bundle scene'
}
if (($Texture -and $Scene) -or ($Audio -and ($Texture -or $Scene))) { throw 'Select only one asset type' }
if ($WideEmbeddedPng -and ($EmbeddedPlatform -cne 'windows' -or $Sprites -or $Independent -or
    (!$Texture -and !($Scene -and $PairedTexture)))) {
    throw 'WideEmbeddedPng is limited to Windows embedded PNG texture preflight'
}
$kind, $index, $suffix, $record, $limit = if ($Audio) {
    "BE5","audio.txt","beaudio","accepted.be5",6291456
} elseif ($Texture) {
    "BE3","texture.txt","betex","accepted.be3",$(if ($WideEmbeddedPng) {33554444} else {16777228})
} elseif ($Scene) {
    "BE2","scene.txt","bemesh","accepted.be2",$(if ($PSCmdlet.ParameterSetName -eq 'Check') {138674680} else {8650836})
} else { "BE1","manifest.txt","rgb","accepted.be1",3 }
$ascii = [Text.Encoding]::ASCII
function Check-Behavior([float[]]$words) {
    if ($words.Length -lt 153) { throw 'Behavior requires visible geometry' }
    for ($i = 22; $i -lt 120; $i++) {
        $v = $words[$i]
        if (![float]::IsFinite($v) -or $v % 1 -or [Math]::Abs($v) -gt 16777215) { throw "Invalid behavior number at $i" }
    }
    if ($words[22] -lt 1 -or $words[22] -gt 65535 -or $words[23] -lt 1) { throw 'Invalid behavior header' }
    $ids = [Collections.Generic.HashSet[int]]::new()
    $last = 0
    for ($i = 24; $i -lt 120; $i += 8) {
        $id = $words[$i]
        if (!$id) {
            for ($j = $i; $j -lt 120; $j++) {
                if ($words[$j] -ne 0) { throw 'Invalid behavior padding' }
            }
            break
        }
        if ($id -le $last -or $id -gt 65535) { throw 'Invalid behavior state order' }
        $last = $id
        [void]$ids.Add([int]$id)
        $after = $words[$i+3]
        if ($after -lt 0 -or $after -gt 65535 -or (($after -eq 0) -ne ($words[$i+4] -eq 0))) { throw 'Invalid behavior deadline' }
        if ([Math]::Abs($words[$i+5]) -gt 30 -or $words[$i+6] -lt -1 -or [Math]::Abs($words[$i+7]) -gt 10000) {
            throw 'Invalid behavior output'
        }
    }
    if (!$ids.Contains([int]$words[23])) { throw 'Missing behavior initial' }
    for ($i = 24; $i -lt 120 -and $words[$i]; $i += 8) {
        foreach ($offset in 1,2,4) {
            $target = [int]$words[$i+$offset]
            if ($target -and !$ids.Contains($target)) { throw 'Missing behavior target' }
        }
    }
}
function Read-Asset([string]$Name, [int]$Limit) {
    if ($SourceDir) {
        $path = Get-Item -LiteralPath (Join-Path $SourceDir $Name)
        if ($path.Length -gt $Limit) { throw "Oversized $Name" }
        return ,([IO.File]::ReadAllBytes($path.FullName))
    }
    $uri = [uri]::new($UpdateUrl.AbsoluteUri.TrimEnd('/') + '/' + $Name)
    $client = if ($Limit -eq 192) { $indexClient } else { $assetClient }
    $bytes = $client.GetByteArrayAsync($uri).GetAwaiter().GetResult()
    if ($bytes.Length -gt $Limit) { throw "Oversized $Name" }
    return ,$bytes
}
function Verify-Manifest([string]$Text) {
    if (!$Text.StartsWith($kind + ":", [StringComparison]::Ordinal) -or $Text -cnotmatch '\ABE[1235]:([1-9][0-9]{0,9}):([0-9a-f]{64}):([A-Za-z0-9+/]{86}==)\z') { throw 'Invalid manifest' }
    $signature = [Convert]::FromBase64String($Matches[3])
    $message = $ascii.GetBytes($signatureDomain + $Text.Substring(0, $Text.LastIndexOf(':')))
    if ([long]$Matches[1] -gt 2147483647 -or [Convert]::ToBase64String($signature) -cne $Matches[3] -or
        !$key.VerifyData($message, $signature, [HashAlgorithmName]::SHA256, [DSASignatureFormat]::IeeeP1363FixedFieldConcatenation)) { throw 'Signature rejected' }
    return @{ Version=[int]$Matches[1]; Hash=$Matches[2] }
}
function Texture-Depth([byte[]]$Data) {
    $maxBytes=if ($WideEmbeddedPng) {33554444} else {16777228}
    if (![BitConverter]::IsLittleEndian -or $Data.Length -lt 16 -or $Data.Length -gt $maxBytes) { throw 'Invalid texture header' }
    $blocks=$false
    switch -CaseSensitive ($ascii.GetString($Data,0,4)) {
        { ($_ -ceq 'BTA4' -and $EmbeddedPlatform -in 'ios','android') -or
          ($_ -ceq 'BTB7' -and $EmbeddedPlatform -eq 'windows') } {
            $width=[BitConverter]::ToUInt16($Data,4)
            $height=[BitConverter]::ToUInt16($Data,6)
            $depth=[BitConverter]::ToUInt32($Data,8)
            if ($depth -lt 1 -or $depth -gt 64) { throw 'Invalid block texture layers' }
            $blocks=$true
        }
        'BTX1' {
            $width = [BitConverter]::ToUInt32($Data,4)
            $height = [BitConverter]::ToUInt32($Data,8)
            $depth = 1
        }
        'BTX2' {
            $width = [BitConverter]::ToUInt16($Data,4)
            $height = [BitConverter]::ToUInt16($Data,6)
            $depth = [BitConverter]::ToUInt32($Data,8)
            if ($depth -lt 2 -or $depth -gt 64) { throw 'Invalid texture layer count' }
        }
        default { throw 'Invalid texture header' }
    }
    $axis=if ($WideEmbeddedPng) {4096} else {2048}
    $pixels=if ($WideEmbeddedPng) {8388608} else {4194304}
    if ($WideEmbeddedPng -and ($ascii.GetString($Data,0,4) -cne 'BTX1' -or $depth -ne 1)) {
        throw 'WideEmbeddedPng requires one uncompressed BTX1 layer'
    }
    if ($width -lt 1 -or $width -gt $axis -or $height -lt 1 -or $height -gt $axis -or
        1L*$width*$height*$depth -gt $pixels) { throw 'Invalid texture dimensions or length' }
    $stride=if($blocks){16L*(($width+3) -shr 2)*(($height+3) -shr 2)}else{4L*$width*$height}
    if ($Data.Length -ne 12+$stride*$depth) { throw 'Invalid texture dimensions or length' }
    if ($Sprites -and ($width -ne 512 -or $height -ne 512 -or $depth -ne 1)) {
        throw 'Sprites require a 512x512 BTX1 atlas'
    }
    return [int]$depth
}
function Verify-Content([byte[]]$Bytes, [string]$Hash) {
    if ($Bytes.Length -gt $limit -or ($Hash -and [Convert]::ToHexString([SHA256]::HashData($Bytes)) -ne $Hash)) { throw 'Asset integrity failure' }
    if ($Audio) {
        if (![BitConverter]::IsLittleEndian -or $Bytes.Length -lt 24 -or $Bytes.Length%4 -or
            $ascii.GetString($Bytes,0,4) -cne 'BAK1' -or [BitConverter]::ToUInt32($Bytes,4) -ne 48000) { throw 'Invalid audio header' }
        $count = [BitConverter]::ToUInt32($Bytes,8)
        if (!$count -or $count -gt 64) { throw 'Invalid audio count' }
        $pos = 12
        $last = 0
        for ($i = 0; $i -lt $count; $i++) {
            if ($pos+8 -gt $Bytes.Length) { throw 'Missing audio clip' }
            $id = [BitConverter]::ToUInt32($Bytes,$pos)
            $frames = [BitConverter]::ToUInt32($Bytes,$pos+4)
            if (($i -eq 0 -and $id -ne 1) -or $id -le $last -or $id -gt 65535 -or !$frames -or $frames -gt 480000) { throw 'Invalid audio clip' }
            $last = $id
            $pos += 8+4*$frames
        }
        if ($pos -ne $Bytes.Length) { throw 'Invalid audio length' }
        return
    }
    if ($Texture) {
        $depth = Texture-Depth $Bytes
        if ($LayerCount) { $LayerCount.Value = $depth }
        return
    }
    # BEM3 is an embedded scene format. Keep independent signed BE2 limits.
    $chunked=$Scene -and $Bytes.Length -ge 244 -and $ascii.GetString($Bytes,0,4) -ceq 'BEM3'
    if ($chunked) {
        if ($PSCmdlet.ParameterSetName -ne 'Check') { throw 'Expected a BE2 update' }
        $flags=[BitConverter]::ToUInt32($Bytes,8)
        $chunks=[BitConverter]::ToUInt32($Bytes,12)
        $triangles=[BitConverter]::ToUInt32($Bytes,16)
        if ([BitConverter]::ToUInt32($Bytes,4) -ne 1 -or $flags -gt 1 -or [BitConverter]::ToUInt32($Bytes,20) -ne 0 -or
            $chunks -lt 1 -or $chunks -gt 65536 -or $triangles -lt 1 -or $triangles -gt 1048576) { throw 'Invalid BEM3 header' }
        $prefix=84+396*$flags
        if ($Bytes.Length -ne 24+$prefix+4*$chunks+132*$triangles -or
            ([BitConverter]::ToSingle($Bytes,108) -eq -16777216) -ne [bool]$flags) { throw 'Invalid BEM3 layout' }
        $decoded=[byte[]]::new($prefix+132*$triangles)
        [Buffer]::BlockCopy($Bytes,24,$decoded,0,$prefix)
        $at=24+$prefix
        $written=$prefix
        for($i=0;$i -lt $chunks;$i++){
            $n=[BitConverter]::ToUInt32($Bytes,$at)
            if ($n -lt 1 -or $n -gt 65536 -or $written+132*$n -gt $decoded.Length) { throw 'Invalid BEM3 page' }
            [Buffer]::BlockCopy($Bytes,($at+4),$decoded,$written,(132*$n))
            $written+=132*$n
            $at+=4+132*$n
        }
        if ($written -ne $decoded.Length) { throw 'Incomplete BEM3 pages' }
        $Bytes=$decoded
    }
    if (($Scene -and ($Bytes.Length -lt 216 -or (!$chunked -and $Bytes.Length -gt 8650836) -or ($Bytes.Length-84)%132)) -or (!$Scene -and $Bytes.Length -ne 3)) { throw 'Asset integrity failure' }
    if ($Scene) {
        if (![BitConverter]::IsLittleEndian) { throw 'Requires little endian CPU' }
        $values = [float[]]::new($Bytes.Length/4)
        $required = 0
        [Buffer]::BlockCopy($Bytes, 0, $values, 0, $Bytes.Length)
        $first = 21
        if ($values[21] -eq -16777216) {
            Check-Behavior $values
            $values[21] = 0 # Exclude only the reserved marker from the bounds scan of this private copy.
            $first = 120
        }
        # Enumerable.Min(Single) propagates NaN. Scan the contiguous array in
        # .NET; only pay for per-word PowerShell diagnostics on a bad stream.
        $lo = [Linq.Enumerable]::Min($values)
        if ([float]::IsNaN($lo) -or $lo -lt -16777215 -or [Linq.Enumerable]::Max($values) -gt 16777215) {
            for ($i=0; $i -lt $values.Length; $i++) {
                if (![float]::IsFinite($values[$i]) -or [Math]::Abs($values[$i]) -gt 16777215) { throw "Invalid float at $i" }
            }
            throw 'Invalid float range'
        }
        # RGB is per vertex; material codes must agree across each triangle.
        for ($i=$first+6; $i -lt $values.Length; $i+=33) {
            $rgb = $values[$i]
            if ($rgb -lt 0 -or $rgb % 1) { throw "Invalid RGB at $i" }
            $b = $values[$i+11]
            $c = $values[$i+22]
            if ($b -ne $rgb -and ($b -lt 0 -or $b % 1)) { throw "Invalid RGB at $($i+11)" }
            if ($c -ne $rgb -and ($c -lt 0 -or $c % 1)) { throw "Invalid RGB at $($i+22)" }
            $v = $values[$i+4]
            $material = if ($v -gt 515) { $v % 1024 } else { $v }
            if ($v -ne 0 -and $v -ne 1 -and ($v -gt 16899 -or $material -lt 256 -or $material -gt 515 -or $material % 1)) {
                throw "Invalid rotation or material code at $($i+4)"
            }
            if ($values[$i+15] -ne $v) { throw "Mixed material codes at $($i+15)" }
            if ($values[$i+26] -ne $v) { throw "Mixed material codes at $($i+26)" }
            $layer = if ($material -lt 2) { [int]$material } else { ([int]$material - 256) -shr 2 }
            if ($layer -gt $required) { $required = $layer }
        }
        if ($independentFeed -and $required -gt 1) { throw 'Multi-layer scene requires a BE4 bundle' }
        if ($null -ne $PairedTexture -and $required -gt (Texture-Depth $PairedTexture)) { throw 'Missing texture layer in bundle' }
        if ($LayerCount) { $LayerCount.Value = $required }
    }
}
if ($PSCmdlet.ParameterSetName -eq 'Check') {
    Verify-Content $ValidatePayload
    return
}
function Write-Atomic([string]$File, [object]$Data) {
    $tmp = Join-Path $dir ([IO.Path]::GetRandomFileName())
    if ($Data -is [byte[]]) { [IO.File]::WriteAllBytes($tmp, $Data) }
    else { [IO.File]::WriteAllText($tmp, $Data) }
    [IO.File]::Move($tmp, (Join-Path $dir $File), $true)
}
$key = [ECDsa]::Create()
$handler = [Net.Http.HttpClientHandler]::new()
$handler.AllowAutoRedirect = $false
$handler.UseCookies = $false
$indexClient = [Net.Http.HttpClient]::new($handler, $false)
$assetClient = [Net.Http.HttpClient]::new($handler, $false)
$indexClient.Timeout = $assetClient.Timeout = [TimeSpan]::FromSeconds(10)
$indexClient.MaxResponseContentBufferSize = 192
$assetClient.MaxResponseContentBufferSize = $limit
$lock = $null
try {
    if ($PSCmdlet.ParameterSetName -eq 'Remote') {
        if (!$UpdateUrl -or !$UpdateUrl.IsAbsoluteUri -or $UpdateUrl.Scheme -notin 'https','http' -or
            !$UpdateUrl.Host -or $UpdateUrl.Port -lt 1 -or $UpdateUrl.UserInfo -or $UpdateUrl.Query -or $UpdateUrl.Fragment -or
            $UpdateUrl.OriginalString -notmatch '\Ahttps?://[^/?#@\\\s]+(?:/[^?#\\\s]*)?\z') {
            throw 'Expected HTTPS or explicit HTTP base URL'
        }
        if ($UpdateUrl.Scheme -eq 'http') {
            Write-Warning 'HTTP update traffic is unencrypted. Use HTTPS in production. Signatures and content checks remain mandatory.'
        }
    }
    $der = [IO.File]::ReadAllBytes((Get-Item -LiteralPath $PublicKey).FullName)
    $used = 0
    $key.ImportSubjectPublicKeyInfo($der, [ref]$used)
    if ($used -ne $der.Length -or $key.ExportParameters($false).Curve.Oid.Value -ne '1.2.840.10045.3.1.7') { throw 'Expected P-256 SPKI' }
    $dir = [IO.Directory]::CreateDirectory($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Cache)).FullName
    $lock = [IO.File]::Open((Join-Path $dir '.update.lock'), 'OpenOrCreate', 'Write', 'None')
    $saved = Join-Path $dir $record
    $version = 0
    if ([IO.File]::Exists($saved)) {
        if ((Get-Item -LiteralPath $saved).Length -gt (200 + 2*$limit)) { throw 'Invalid cache' }
        $manifest, $hex = [IO.File]::ReadAllText($saved).Split('|')
        $old = Verify-Manifest $manifest
        $bytes = [Convert]::FromHexString($hex)
        Verify-Content $bytes $old.Hash
        $version = $old.Version
    }
    if (!$Offline) {
        $next = $ascii.GetString((Read-Asset $index 192))
        $candidate = Verify-Manifest $next
        if ($candidate.Version -lt $version -or ($candidate.Version -eq $version -and $candidate.Hash -ne $old.Hash)) { throw 'Stale or conflicting version' }
        if ($candidate.Version -gt $version) {
            if (!$version -or $candidate.Hash -ne $old.Hash) {
                $bytes = Read-Asset "$($candidate.Hash).$suffix" $limit
                Verify-Content $bytes $candidate.Hash
            }
            Write-Atomic $record "$next|$([Convert]::ToHexString($bytes))"
            $version = $candidate.Version
        }
    }
    if (!$version) { throw 'No verified offline resource' }
    # A crash between the two renames is repairable with -Offline.
    if ($Scene -or $Texture -or $Audio) {
        Write-Atomic "active.$suffix" $bytes
        "$kind active version=$version bytes=$($bytes.Length)"
        return
    }
    $color = [Convert]::ToInt32([Convert]::ToHexString($bytes),16)
    Write-Atomic 'active.rgb.txt' ([string]$color)
    "BE1 active version=$version rgb=$color"
} finally {
    if ($lock) { $lock.Dispose() }
    $indexClient.Dispose()
    $assetClient.Dispose()
    $handler.Dispose()
    $key.Dispose()
}
