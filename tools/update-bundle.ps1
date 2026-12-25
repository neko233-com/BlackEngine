#requires -Version 7.5
using namespace System.Security.Cryptography
using namespace System.Security.Cryptography.X509Certificates
[CmdletBinding(DefaultParameterSetName='Remote')]
param(
    [Parameter(Mandatory,ParameterSetName='Remote')][uri]$UpdateUrl,
    [Parameter(ParameterSetName='Remote')][string]$LoopbackCA,
    [Parameter(Mandatory,ParameterSetName='Local')][string]$SourceDir,
    [Parameter(Mandatory,ParameterSetName='Offline')][switch]$Offline,
    [Parameter(Mandatory)][string]$PublicKey,
    [string]$Cache = (Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'BlackEngine/Player'),
    [string]$AssetGroup = '',
    [switch]$Sprites,
    [switch]$Particles,
    [string]$ApplicationId,
    [ValidateRange(0,9999)][int]$Bucket
)
$ErrorActionPreference = 'Stop'
# The Windows packer pins this literal in the two standalone installed tools.
$boundApplicationId = ''
$boundParticleSupport = $null
$boundSpriteProfile = $null
if ($null -ne $boundParticleSupport) {
    if ($PSBoundParameters.ContainsKey('Particles') -and [bool]$Particles -ne $boundParticleSupport) {
        throw 'Installed particle capability mismatch'
    }
    $Particles = $boundParticleSupport
}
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
Set-StrictMode -Version Latest
$ascii = [Text.Encoding]::GetEncoding(20127,[Text.EncoderFallback]::ExceptionFallback,[Text.DecoderFallback]::ExceptionFallback)
$partSize = 262144
$catalogLimit = 262144
$nodeId = '\A[a-z][a-z0-9_-]{0,31}\z'
$assetKinds = 1,2,3,5
# Canonical BPQ1 quality key order and bounds; mirrors
# src/render/PerformanceProfile.wang OverrideIssue exactly.
$qualityKeys = 'render_scale_percent','shadow_map_size','shadow_cascades','virtual_shadow_map',
               'vsm_virtual_pages','vsm_physical_pages','gi_probes','gi_bounces',
               'lod_error_percent','visibility_percent','texture_mip_bias','particle_budget',
               'post_quality','target_fps'
$qualityRanges = @{
    render_scale_percent=@(50,200); shadow_map_size=@(256,16384); shadow_cascades=@(1,4);
    virtual_shadow_map=@(0,1); vsm_virtual_pages=@(0,65536); vsm_physical_pages=@(0,16384);
    gi_probes=@(0,16384); gi_bounces=@(0,4); lod_error_percent=@(25,400);
    visibility_percent=@(25,400); texture_mip_bias=@(0,4); particle_budget=@(0,1048576);
    post_quality=@(0,3); target_fps=@(30,120)
}
$qualityPresets = @(
    ,([int[]]@(67,512,1,0,0,0,0,0,200,50,2,4096,0,30))
    ,([int[]]@(75,1024,2,0,0,0,64,1,150,75,1,16384,1,60))
    ,([int[]]@(100,2048,3,1,2048,512,256,2,100,100,0,65536,2,60))
    ,([int[]]@(100,4096,4,1,8192,2048,1024,3,75,150,0,262144,3,120))
)
$stats = @{ Reused=0; Fetched=0; Downloaded=0 }
if (![BitConverter]::IsLittleEndian) { throw 'BE4 requires little endian CPU' }
if ($AssetGroup -and $AssetGroup -cnotmatch $nodeId) { throw 'Invalid AssetGroup' }
if ($PSCmdlet.ParameterSetName -eq 'Remote') {
    if (!$UpdateUrl -or !$UpdateUrl.IsAbsoluteUri -or $UpdateUrl.Scheme -notin 'https','http' -or
        !$UpdateUrl.Host -or $UpdateUrl.Port -lt 1 -or $UpdateUrl.UserInfo -or $UpdateUrl.Query -or $UpdateUrl.Fragment -or
        $UpdateUrl.OriginalString -notmatch '\Ahttps?://[^/?#@\\\s]+(?:/[^?#\\\s]*)?\z') {
        throw 'Expected HTTPS or explicit HTTP base URL'
    }
    if ($LoopbackCA -and ($UpdateUrl.Scheme -ne 'https' -or $UpdateUrl.Host -cne '127.0.0.1')) {
        throw 'LoopbackCA is limited to https://127.0.0.1'
    }
    if ($UpdateUrl.Scheme -eq 'http') {
        Write-Warning 'HTTP update traffic is unencrypted. Use HTTPS in production. Signatures and content checks remain mandatory.'
    }
}

function Digest([byte[]]$Bytes) { [Convert]::ToHexStringLower([SHA256]::HashData($Bytes)) }
function Decode-Wire([byte[]]$Bytes) {
    try { $text = $ascii.GetString($Bytes) }
    catch { throw 'Invalid BE4 ASCII encoding' }
    if ($text -cmatch '[^\x21-\x7e\n]') { throw 'Invalid BE4 control character or whitespace' }
    return $text
}
function Directory([string]$Path) {
    $item = [IO.Directory]::CreateDirectory($Path)
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Invalid cache directory' }
    return $item.FullName
}
function Atomic([string]$Path, [byte[]]$Bytes) {
    $tmp = "$Path.$([guid]::NewGuid().ToString('N')).part"
    try {
        $f = [IO.File]::Open($tmp,'CreateNew','Write','None')
        try {
            $f.Write($Bytes,0,$Bytes.Length)
            $f.Flush($true)
        } finally { $f.Dispose() }
        [IO.File]::Move($tmp,$Path,$true)
    } finally { [IO.File]::Delete($tmp) }
}
function Read-Bounded([string]$Path,[int]$Limit) {
    $file = Get-Item -LiteralPath $Path -Force
    if ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Unexpected file link' }
    $f = [IO.File]::Open($file.FullName,'Open','Read','Read')
    try {
        if ($f.Length -gt $Limit) { throw "Oversized file: $($file.Name)" }
        $bytes = [byte[]]::new($f.Length)
        $f.ReadExactly($bytes,0,$bytes.Length)
        return ,$bytes
    } finally { $f.Dispose() }
}
function Fetch([string]$Name,[int]$Limit) {
    if ($Offline) { throw "Missing offline asset: $Name" }
    if ($SourceDir) { return ,(Read-Bounded (Join-Path $SourceDir $Name) $Limit) }
    $uri = [uri]::new($UpdateUrl.AbsoluteUri.TrimEnd('/') + '/' + $Name)
    # Share the connection pool but apply a response limit for each object.
    $client = [Net.Http.HttpClient]::new($handler,$false)
    try {
        $client.MaxResponseContentBufferSize = $Limit
        $client.Timeout = [TimeSpan]::FromSeconds(12)
        $data = $client.GetByteArrayAsync($uri).GetAwaiter().GetResult()
        if ($data.Length -gt $Limit) { throw "Oversized $Name" }
        return ,$data
    } finally { $client.Dispose() }
}
function Index-Info([string]$Text) {
    if ($Text -cnotmatch '\A(BE4:([1-9][0-9]{0,9}):([a-f0-9]{64})):([A-Za-z0-9+/]{86}==)\z' -or
        [long]$Matches[2] -gt 2147483647) { throw 'Invalid BE4 manifest' }
    $sig = [Convert]::FromBase64String($Matches[4])
    if ([Convert]::ToBase64String($sig) -cne $Matches[4] -or
        !$key.VerifyData($ascii.GetBytes($signatureDomain+$Matches[1]),$sig,[HashAlgorithmName]::SHA256,[DSASignatureFormat]::IeeeP1363FixedFieldConcatenation)) {
        throw 'BE4 signature rejected'
    }
    return @{ Version=[int]$Matches[2]; Hash=$Matches[3]; Text=$Text }
}
function Asset-Info([string]$Id,[string]$Type,[string]$Length,[string]$Hashes,$Lengths) {
    if ($Type -cnotmatch '\ABE[1235]\z' -or $Length -cnotmatch '\A[1-9][0-9]{0,7}\z') {
        throw 'Invalid catalog dependency'
    }
    $kind = [int]$Type.Substring(2)
    $n = [int]$Length
    $sizes = @(0,3,8650836,16777228,0,6291456)
    $count = [int][Math]::Ceiling($n / $partSize)
    if ($n -gt $sizes[$kind] -or ($kind -eq 1 -and $n -ne 3) -or
        ($kind -eq 2 -and ($n -lt 216 -or ($n-84)%132)) -or ($kind -eq 3 -and ($n -lt 16 -or $n%4)) -or
        ($kind -eq 5 -and ($n -lt 24 -or $n%4)) -or $Hashes.Length -ne (65*$count-1)) { throw 'Invalid catalog size' }
    $ids = $Hashes.Split(',')
    if ($ids.Length -ne $count) { throw 'Invalid chunk count' }
    for ($i=0; $i -lt $count; ++$i) {
        $hash = $ids[$i]
        if ($hash -cnotmatch '\A[0-9a-f]{64}\z') { throw 'Invalid chunk address' }
        if ($null -ne $Lengths) {
            $size = [Math]::Min($partSize,$n-$i*$partSize)
            if ($Lengths.ContainsKey($hash) -and $Lengths[$hash] -ne $size) { throw 'Invalid conflicting chunk lengths' }
            $Lengths[$hash] = $size
        }
    }
    return @{ Id=$Id; Kind=$kind; Size=$n; Chunks=$ids }
}
function Graph-Assets([string[]]$Lines,[string]$Default) {
    # A slot contains a reference to one asset, not a list of dependency
    # paths. Diamonds therefore have bounded cost even in a deep graph.
    $nodes = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    $lengths = [Collections.Generic.Dictionary[string,int]]::new([StringComparer]::Ordinal)
    for ($line=1; $line -lt $Lines.Length; ++$line) {
        $fields = $Lines[$line].Split([char]':',6)
        if ($fields.Length -lt 3 -or $fields[1] -cnotmatch $nodeId -or $nodes.ContainsKey($fields[1])) {
            throw 'Invalid or duplicate graph node'
        }
        $name = $fields[1]
        $slots = [object[]]::new(6)
        if ($fields[0] -ceq 'A' -and $fields.Length -eq 5) {
            $asset = Asset-Info $name $fields[2] $fields[3] $fields[4] $lengths
            $slots[$asset.Kind] = $asset
        } elseif ($fields[0] -ceq 'P' -and $fields.Length -eq 3) {
            $refs = $fields[2].Split([char]',',33)
            if ($refs.Length -gt 32) { throw 'Invalid package reference count' }
            $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
            foreach ($ref in $refs) {
                if ($ref -cnotmatch $nodeId -or !$seen.Add($ref) -or !$nodes.ContainsKey($ref)) {
                    throw 'Invalid package dependency (missing, forward or repeated reference)'
                }
                $child = $nodes[$ref].Slots
                foreach ($kind in $assetKinds) {
                    if (!$child[$kind]) { continue }
                    if ($slots[$kind] -and $slots[$kind].Id -cne $child[$kind].Id) { throw 'Invalid conflicting asset IDs' }
                    $slots[$kind] = $child[$kind]
                }
            }
        } else { throw 'Invalid graph row' }
        $nodes.Add($name,@{ Package=($fields[0] -ceq 'P'); Slots=$slots })
    }
    $selected = if ($AssetGroup) { $AssetGroup } else { $Default }
    foreach ($name in $Default,$selected) {
        if (!$nodes.ContainsKey($name) -or !$nodes[$name].Package) { throw "Invalid AssetGroup or default package: $name" }
        $root = $nodes[$name].Slots
        if (!$root[1] -or !$root[2] -or !$root[3]) { throw "Invalid incomplete asset package: $name" }
    }
    $chosen = $nodes[$selected].Slots
    foreach ($kind in $assetKinds) { if ($chosen[$kind]) { $chosen[$kind] } }
}
function Particle-Words([string[]]$Fields) {
    # Only canonical decimal ASCII, with a minus sign for negative coordinates.
    # Check length and range before narrowing; reject leading zeros and -0.
    $min = 0,0,1,1,1,1,-1000000,-1000000,-1000000,0
    $max = 1,1,2147483646,4096,3600,3600,1000000,1000000,1000000,16777215
    $words = [int[]]::new(10)
    for ($i=0; $i -lt $words.Length; ++$i) {
        $token = $Fields[$i+4]
        if ($token -cnotmatch '\A(?:0|-?[1-9][0-9]{0,9})\z' -or
            [long]$token -lt $min[$i] -or [long]$token -gt $max[$i]) { throw 'Invalid BPK4 particle value' }
        $words[$i] = [int]$token
    }
    return ,$words
}
function Quality-Words([string[]]$Fields) {
    # BPQ1:<rollout>:<defaultID>:<tier 0..3>[:<k=v,...>]
    if ($Fields[3] -cnotmatch '\A[0-3]\z') { throw 'Invalid BPQ1 tier' }
    $tier = [int]$Fields[3]
    $words = [int[]]$qualityPresets[$tier].Clone()
    $mask = 0
    if ($Fields.Length -eq 5) {
        if ($Fields[4].Length -gt 512) { throw 'Invalid BPQ1 overrides' }
        $pairs = $Fields[4].Split([char]',')
        if ($pairs.Length -gt 8) { throw 'Too many BPQ1 overrides' }
        $seen = @{}
        foreach ($pair in $pairs) {
            $bits = $pair.Split([char]'=',3)
            $key = $bits[0]
            $index = [Array]::IndexOf($qualityKeys,$key)
            if ($bits.Length -ne 2 -or $index -lt 0 -or $seen.ContainsKey($key) -or
                $bits[1] -cnotmatch '\A(0|[1-9][0-9]*)\z' -or $bits[1].Length -gt 10) {
                throw "Invalid BPQ1 override: $pair"
            }
            $n = [int]$bits[1]
            $range = $qualityRanges[$key]
            if ($n -lt $range[0] -or $n -gt $range[1] -or
                ($key -ceq 'target_fps' -and $n -notin 30,60,120)) {
                throw "Invalid BPQ1 override range: $pair"
            }
            $seen[$key] = $true
            $mask = $mask -bor (1 -shl $index)
            $words[$index] = $n
        }
    }
    # Preset invariants after overrides (validated against PerformanceProfile.ValidSettings).
    if ($words[3] -eq 1 -and ($words[4] -lt 1 -or $words[5] -lt 1)) { throw 'Invalid BPQ1 VSM combination' }
    return @{ Tier=$tier; Mask=$mask; Words=$words }
}
function Check-Profile($Info) {
    # Check candidates, not the signed version floor. A newer compatible
    # release must be able to repair an old cache after a binary upgrade.
    if ($null -eq $Info.ParticleWords) { return }
    if (($Sprites -or $boundSpriteProfile) -and !$Info.ParticleWords[1]) { throw 'BPK4 sprites require Canvas' }
    if (!$Particles -and $Info.ParticleWords[0]) { throw 'BPK4 requires compiled particle support' }
}
function Catalog([byte[]]$Data,[string]$Expected) {
    if ($Data.Length -gt $catalogLimit -or (Digest $Data) -cne $Expected) { throw 'Invalid BE4 catalog digest' }
    $lines = (Decode-Wire $Data).Split([char]10,514)
    if ($lines.Length -gt 513) { throw 'Invalid graph node count' }
    $speed = 0
    $particleWords = $null
    $quality = $null
    $header = $lines[0]
    if ($header.StartsWith('BPQ1:',[StringComparison]::Ordinal)) {
        $fields = $header.Split([char]':',6)
        if (!$signatureDomain -or $fields.Length -notin 4,5) { throw 'Invalid BPQ1 game header' }
        $quality = Quality-Words $fields
        $header = 'BPK2:' + $fields[1] + ':' + $fields[2]
    } elseif ($header.StartsWith('BPK4:',[StringComparison]::Ordinal)) {
        $fields = $header.Split([char]':',15)
        if (!$signatureDomain -or $fields.Length -ne 14 -or $fields[3] -cnotmatch '\A[1-4]\z') {
            throw 'Invalid BPK4 game header'
        }
        $particleWords = Particle-Words $fields
        $speed = [int]$fields[3]
        $header = 'BPK2:' + $fields[1] + ':' + $fields[2]
    } elseif ($header.StartsWith('BPK3:',[StringComparison]::Ordinal)) {
        if (!$signatureDomain -or $header -cnotmatch '\ABPK3:([^:]+:[^:]+):([1-4])\z') { throw 'Invalid BPK3 game header' }
        $speed = [int]$Matches[2]
        $header = 'BPK2:' + $Matches[1]
    }
    if ($header -cmatch '\ABPK2:(0|[1-9][0-9]{0,4}):([a-z][a-z0-9_-]{0,31})\z') {
        $percentage = [int]$Matches[1]
        if ($percentage -gt 10000) { throw 'Invalid BE4 rollout' }
        $assets = @(Graph-Assets $lines $Matches[2])
        return @{ Rollout=$percentage; Assets=$assets; Raw=$Data; Graph=$true; Speed=$speed; ParticleWords=$particleWords; Quality=$quality }
    }
    if ($AssetGroup) { throw 'Invalid catalog: AssetGroup requires BPK2' }
    if ($Data.Length -gt 8192 -or $lines.Length -notin 4,5 -or $lines[0] -cnotmatch '\ABPK1:(0|[1-9][0-9]{0,4})\z' -or
        [int]$Matches[1] -gt 10000) { throw 'Invalid BE4 catalog' }
    $percentage = [int]$Matches[1]
    $assets = for ($line=1; $line -lt $lines.Length; ++$line) {
        $fields = $lines[$line].Split(':')
        if ($fields.Length -ne 3 -or $fields[0] -cne "BE$($assetKinds[$line-1])") { throw 'Invalid catalog dependency' }
        Asset-Info '' $fields[0] $fields[1] $fields[2] $null
    }
    return @{ Rollout=$percentage; Assets=$assets; Raw=$Data; Graph=$false; Speed=0; ParticleWords=$null; Quality=$null }
}
function Prune([array]$Keep) {
    # Only two catalogs can pin chunks: at most 2*(3 + 8650836 + 16777228 + 6291456) bytes.
    $pinned = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($item in $Keep) {
        foreach ($asset in $item.Assets) {
            foreach ($id in $asset.Chunks) { [void]$pinned.Add("$id.bechunk") }
        }
    }
    foreach ($entry in Get-ChildItem -Force -LiteralPath $chunks -File) {
        if ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Unexpected chunk link' }
        if ($entry.Name -cmatch '\A[0-9a-f]{64}\.bechunk(\.[0-9a-f]{32}\.part)?\z' -and !$pinned.Contains($entry.Name)) {
            [IO.File]::Delete($entry.FullName)
        }
    }
}
function Assemble($Asset,[ref]$LayerCount) {
    $data = [byte[]]::new($Asset.Size)
    $offset = 0
    foreach ($id in $Asset.Chunks) {
        $name = "$id.bechunk"
        $path = Join-Path $chunks $name
        $expected = [Math]::Min($partSize,$data.Length-$offset)
        $part = $null
        if ([IO.File]::Exists($path)) {
            try { $part = Read-Bounded $path $expected } catch [System.IO.IOException] { throw } catch { $part = $null }
        }
        if ($null -ne $part -and $part.Length -eq $expected -and (Digest $part) -ceq $id) {
            $stats.Reused++
        } else {
            $part = Fetch $name $expected
            if ($part.Length -ne $expected -or (Digest $part) -cne $id) { throw "Invalid chunk: $id" }
            Atomic $path $part
            $stats.Fetched++
            $stats.Downloaded += $expected
        }
        [Buffer]::BlockCopy($part,0,$data,$offset,$expected)
        $offset += $expected
    }
    $options = @{}
    if ($null -ne $LayerCount) { $options.LayerCount=$LayerCount }
    & "$PSScriptRoot/update-player.ps1" -ValidatePayload $data -Scene:($Asset.Kind -eq 2) -Texture:($Asset.Kind -eq 3) -Audio:($Asset.Kind -eq 5) -Sprites:$Sprites @options
    return ,$data
}
function Pack([int]$Version, $Info) {
    $color = Assemble $Info.Assets[0]
    # The verified arrays are private here. Compare their layer counts without
    # decoding every vertex a second time just to pair the texture.
    $needed = $available = 0
    $mesh = Assemble $Info.Assets[1] ([ref]$needed)
    $texture = Assemble $Info.Assets[2] ([ref]$available)
    if ($needed -gt $available) { throw 'Missing texture layer in bundle' }
    $sound = [byte[]]::new(0)
    if ($Info.Assets.Count -eq 4) { $sound = Assemble $Info.Assets[3] }
    $quality = $Info.Quality
    $offset = 24
    if ($null -ne $Info.ParticleWords -or $null -ne $quality) { $offset += 40 }
    if ($null -ne $quality) { $offset += 64 }
    $n = $offset + $mesh.Length + $texture.Length + $sound.Length
    $output = [byte[]]::new($n+32)
    if ($null -ne $quality) {
        $ascii.GetBytes('BEP5').CopyTo($output,0)
        if ($null -ne $Info.ParticleWords) { [Buffer]::BlockCopy($Info.ParticleWords,0,$output,24,40) }
        [BitConverter]::GetBytes($quality.Tier).CopyTo($output,64)
        [BitConverter]::GetBytes($quality.Mask).CopyTo($output,68)
        [Buffer]::BlockCopy($quality.Words,0,$output,72,56)
    } elseif ($null -ne $Info.ParticleWords) {
        $ascii.GetBytes('BEP4').CopyTo($output,0)
        [Buffer]::BlockCopy($Info.ParticleWords,0,$output,24,40)
    } elseif ($Info.Speed) {
        $ascii.GetBytes('BEP3').CopyTo($output,0)
    } else {
        $ascii.GetBytes('BEP2').CopyTo($output,0)
    }
    $output[23] = $Info.Speed
    [BitConverter]::GetBytes($Version).CopyTo($output,4)
    [BitConverter]::GetBytes($mesh.Length).CopyTo($output,8)
    [BitConverter]::GetBytes($texture.Length).CopyTo($output,12)
    [BitConverter]::GetBytes($sound.Length).CopyTo($output,16)
    $color.CopyTo($output,20)
    $mesh.CopyTo($output,$offset)
    $texture.CopyTo($output,$offset+$mesh.Length)
    $sound.CopyTo($output,$offset+$mesh.Length+$texture.Length)
    $sha = [SHA256]::Create()
    try { $sha.ComputeHash($output,0,$n).CopyTo($output,$n) } finally { $sha.Dispose() }
    return ,$output
}

$key = [ECDsa]::Create()
$handler = [Net.Http.SocketsHttpHandler]::new()
$handler.AllowAutoRedirect = $false
$handler.UseCookies = $false
$lock = $null
$anchor = $null
try {
    if ($LoopbackCA) {
        # Isolated TLS integration tests only. No trust store writes, bypass
        # callbacks, proxies, redirects or non-loopback destinations.
        $anchor = [X509CertificateLoader]::LoadCertificate((Read-Bounded $LoopbackCA 16384))
        $constraints = $anchor.Extensions['2.5.29.19']
        if (!$constraints -or !$constraints.CertificateAuthority) { throw 'Expected a local root CA certificate' }
        $policy = [X509ChainPolicy]::new()
        $policy.TrustMode = [X509ChainTrustMode]::CustomRootTrust
        $policy.DisableCertificateDownloads = $true
        $policy.RevocationMode = [X509RevocationMode]::NoCheck # ephemeral private CA has no CRL
        [void]$policy.CustomTrustStore.Add($anchor)
        [void]$policy.ApplicationPolicy.Add([Oid]::new('1.3.6.1.5.5.7.3.1'))
        $handler.UseProxy = $false
        $handler.SslOptions.CertificateChainPolicy = $policy
    }
    $der = Read-Bounded $PublicKey 256
    $used = 0
    $key.ImportSubjectPublicKeyInfo($der,[ref]$used)
    if ($used -ne $der.Length -or $key.ExportParameters($false).Curve.Oid.Value -ne '1.2.840.10045.3.1.7') { throw 'Expected P-256 SPKI' }
    $dir = Directory ($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Cache))
    $lock = [IO.File]::Open((Join-Path $dir '.update.lock'),'OpenOrCreate','Write','None')
    $store = Directory (Join-Path $dir 'bundle')
    $chunks = Directory (Join-Path $store 'chunks')
    $accepted = Join-Path $store 'accepted.be4'
    $active = Join-Path $dir 'active.bepack'
    $previous = $null
    $floor = 0
    if ([IO.File]::Exists($accepted)) {
        # Commit selector and signed bytes in one rename. A missing binding
        # is accepted only for pre-graph BPK1/default records.
        $saved = (Decode-Wire (Read-Bounded $accepted ($catalogLimit+192+1+38))).Split([char]10,2)
        if ($saved.Length -ne 2) { throw 'Invalid accepted record' }
        $bound = $saved[0].StartsWith('BPG1:',[StringComparison]::Ordinal)
        if ($bound) {
            if ($saved[0] -cne "BPG1:$AssetGroup") { throw 'AssetGroup mismatch: use a separate cache' }
            $saved = $saved[1].Split([char]10,2)
        } elseif ($AssetGroup) { throw 'AssetGroup mismatch: use a separate cache' }
        if ($saved.Length -ne 2) { throw 'Invalid accepted record' }
        $index = Index-Info $saved[0]
        $previous = Catalog ($ascii.GetBytes($saved[1])) $index.Hash
        if ($previous.Graph -ne $bound) { throw 'Invalid accepted AssetGroup binding' }
        $floor = $index.Version
    }
    $cohort = Join-Path $store 'bucket'
    if (!$PSBoundParameters.ContainsKey('Bucket')) {
        if (![IO.File]::Exists($cohort)) { Atomic $cohort ($ascii.GetBytes([string][RandomNumberGenerator]::GetInt32(10000))) }
        $rawBucket = $ascii.GetString((Read-Bounded $cohort 4))
        if ($rawBucket -cnotmatch '\A(0|[1-9][0-9]{0,3})\z') { throw 'Invalid rollout bucket' }
        $Bucket = [int]$rawBucket
    }
    if ($Offline) {
        if (!$previous) { throw 'No verified offline bundle' }
        $catalog = $previous
    } else {
        $next = Index-Info (Decode-Wire (Fetch 'bundle.txt' 192))
        if ($next.Version -lt $floor -or ($next.Version -eq $floor -and $index.Hash -cne $next.Hash)) {
            throw 'Stale or conflicting BE4 version'
        }
        if ($next.Version -eq $floor) {
            $catalog = $previous
        } else {
            $index = $next
            $catalog = Catalog (Fetch "$($index.Hash).becat" $catalogLimit) $index.Hash
            Check-Profile $catalog
            if ($Bucket -ge $catalog.Rollout) {
                "BE4 skipped version=$($index.Version) bucket=$Bucket rollout=$($catalog.Rollout)"
                return
            }
            $keep = @($catalog)
            if ($previous) { $keep += $previous }
            Prune $keep
        }
    }
    if ($index.Version -eq $floor) { Check-Profile $catalog }
    # One signed commit pointer. A crash before the derived player file is
    # replaced can be repaired from the new pinned chunks by running -Offline.
    $output = Pack $index.Version $catalog
    if ($index.Version -gt $floor) {
        $binding = if ($catalog.Graph) { "BPG1:$AssetGroup" + [char]10 } else { '' }
        $record = $ascii.GetBytes($binding + $index.Text + [char]10 + $ascii.GetString($catalog.Raw))
        Atomic $accepted $record
    }
    if (![IO.File]::Exists($active) -or (Get-FileHash -LiteralPath $active).Hash -ne (Digest $output)) {
        Atomic $active $output
    }
    if ($index.Version -gt $floor) { Prune @($catalog) }
    "BE4 active version=$($index.Version) fetched=$($stats.Fetched) reused=$($stats.Reused) bytes=$($stats.Downloaded)"
} finally {
    if ($lock) { $lock.Dispose() }
    $key.Dispose()
    $handler.Dispose()
    if ($anchor) { $anchor.Dispose() }
}
