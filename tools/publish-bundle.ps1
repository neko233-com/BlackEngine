#requires -Version 7.5
using namespace System.Security.Cryptography
[CmdletBinding(DefaultParameterSetName='Fixed')]
param(
    [Parameter(Mandatory)][ECDsa]$Signer,
    [Parameter(Mandatory)][ValidateRange(1,2147483647)][int]$Version,
    [Parameter(Mandatory,ParameterSetName='Fixed')][ValidatePattern('\A[0-9a-fA-F]{6}\z')][string]$Rgb,
    [Parameter(Mandatory,ParameterSetName='Fixed')][string]$Mesh,
    [Parameter(Mandatory,ParameterSetName='Fixed')][string]$Texture,
    [Parameter(ParameterSetName='Fixed')][string]$Audio,
    [Parameter(Mandatory,ParameterSetName='Graph')][string]$Graph,
    [Parameter(ParameterSetName='Graph')][ValidateRange(1,4)][int]$GameSpeed,
    [Parameter(ParameterSetName='Graph')][ValidateRange(0,3)][int]$QualityTier = -1,
    [Parameter(ParameterSetName='Graph')][string]$QualityOverrides = '',
    [Parameter(Mandatory,ParameterSetName='Project')][string]$Project,
    [Parameter(ParameterSetName='Fixed')][Parameter(ParameterSetName='Graph')][string]$ApplicationId,
    [Parameter(ParameterSetName='Graph')][Parameter(ParameterSetName='Project')][string]$CookCache = "$PSScriptRoot/../build/graph-cache",
    [Parameter(ParameterSetName='Graph')][Parameter(ParameterSetName='Project')][switch]$Rebuild,
    [Parameter(ParameterSetName='Graph')][Parameter(ParameterSetName='Project')][switch]$SkipUnchanged,
    [Parameter(ParameterSetName='Graph')][Parameter(ParameterSetName='Project')][ref]$Inputs,
    [Parameter(Mandatory)][string]$OutDir,
    [ValidateRange(0,10000)][int]$Rollout = 10000
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/player-boundary.ps1"
foreach ($path in $Graph,$Mesh,$Texture,$Audio) { Assert-BePlayerInput $path }
$signatureDomain = ''
$settingsInputs = @{}
$particleHeader = ''
$qualityHeader = ''
$night = $false
if ($QualityOverrides -ne '') {
    if ($QualityTier -lt 0) { throw 'QualityOverrides requires QualityTier' }
    $ranges = @{
        render_scale_percent=@(50,200); shadow_map_size=@(256,16384); shadow_cascades=@(1,4);
        virtual_shadow_map=@(0,1); vsm_virtual_pages=@(0,65536); vsm_physical_pages=@(0,16384);
        gi_probes=@(0,16384); gi_bounces=@(0,4); lod_error_percent=@(25,400);
        visibility_percent=@(25,400); texture_mip_bias=@(0,4); particle_budget=@(0,1048576);
        post_quality=@(0,3); target_fps=@(30,120)
    }
    $pairs = $QualityOverrides.Split(',')
    if ($pairs.Count -gt 8) { throw 'Too many quality overrides' }
    $seen = @{}
    $canonical = @()
    foreach ($pair in $pairs) {
        $bits = $pair.Split('=')
        if ($bits.Count -ne 2 -or !$ranges.ContainsKey($bits[0]) -or $seen.ContainsKey($bits[0]) -or
            $bits[1] -cnotmatch '\A(0|[1-9][0-9]*)\z' -or $bits[1].Length -gt 10) { throw "Invalid quality override: $pair" }
        $n = [int]$bits[1]
        $range = $ranges[$bits[0]]
        if ($n -lt $range[0] -or $n -gt $range[1] -or
            ($bits[0] -ceq 'target_fps' -and $n -notin 30,60,120)) {
            throw "Quality override out of range: $pair"
        }
        $seen[$bits[0]] = $true
        $canonical += ("$($bits[0])=$n")
    }
    [Array]::Sort($canonical)
    $QualityOverrides = $canonical -join ','
}
if ($QualityTier -ge 0) {
    # Header layout keeps defaultID at index 2 like BPK2/3/4.
    $qualityHeader = if ($QualityOverrides) { "BPQ1:${Rollout}:main:${QualityTier}:$QualityOverrides" }
                     else { "BPQ1:${Rollout}:main:${QualityTier}" }
}
if ($PSCmdlet.ParameterSetName -eq 'Project') {
    $Project = (Get-Item -LiteralPath $Project).FullName
    $ApplicationId = (& "$PSScriptRoot/player-identity.ps1" -Project $Project -RequireGraph).applicationId
    foreach ($name in 'game.settings.json','player.settings.json','blackengine.project.json') {
        $path = (Get-Item -LiteralPath "$Project/$name").FullName
        $settingsInputs[$path] = (Get-FileHash -LiteralPath $path).Hash
    }
    $settings = & "$PSScriptRoot/read-game-settings.ps1" -Project $Project
    $meta=Get-Content -LiteralPath "$Project/blackengine.project.json" -Raw | ConvertFrom-Json -AsHashtable
    $sprites=$meta.template -ceq 'demo2d'
    $particleDigest=$null
    $fx=& "$PSScriptRoot/read-particle-settings.ps1" -Project $Project -Sprites:$sprites -Digest ([ref]$particleDigest)
    if ($fx) {
        $particleHeader=@([int]$fx.enabled,[int]$fx.canvas,$fx.seed,$fx['count'],$fx.life,$fx.interval,
                          $fx.x,$fx.y,$fx.z,$fx.rgb) -join ':'
    }
    $GameSpeed = $settings.speed
    $night = $settings.palette -eq 1
    $Graph = Join-Path $Project 'assets/game.graph.json'
    $signatureDomain = "BEP1:${ApplicationId}:"
} elseif ($PSBoundParameters.ContainsKey('ApplicationId')) {
    $null = & "$PSScriptRoot/player-identity.ps1" -ApplicationId $ApplicationId
    $signatureDomain = "BEP1:${ApplicationId}:"
}
if ($GameSpeed -and !$signatureDomain) { throw 'GameSpeed requires ApplicationId' }
if ($Signer.ExportParameters($false).Curve.Oid.Value -ne '1.2.840.10045.3.1.7') { throw 'Expected P-256' }
$dir = [IO.Directory]::CreateDirectory($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutDir)).FullName
$ascii = [Text.Encoding]::ASCII
function Write-ObjectFile([string]$Name,[byte[]]$Data) {
    $temp = Join-Path $dir ([IO.Path]::GetRandomFileName())
    try {
        [IO.File]::WriteAllBytes($temp, $Data)
        [IO.File]::Move($temp, (Join-Path $dir $Name), $true)
    } finally { [IO.File]::Delete($temp) }
}
function Publish-Object([string]$Suffix,[byte[]]$Data) {
    $digest = [Convert]::ToHexStringLower([SHA256]::HashData($Data))
    $name = "$digest.$Suffix"
    $path = Join-Path $dir $name
    if (![IO.File]::Exists($path) -or (Get-FileHash -LiteralPath $path).Hash -ne $digest) {
        Write-ObjectFile $name $Data
    }
    return $digest
}
function Publish-Asset([string]$Kind,[byte[]]$Data,[ref]$Layers) {
    $depth = 0
    & "$PSScriptRoot/update-player.ps1" -ValidatePayload $Data -Scene:($Kind -eq 'BE2') -Texture:($Kind -eq 'BE3') -Audio:($Kind -eq 'BE5') -LayerCount ([ref]$depth)
    if ($Layers) { $Layers.Value = $depth }
    $parts = for ($i=0; $i -lt $Data.Length; $i+=262144) {
        $size = [Math]::Min(262144, $Data.Length-$i)
        $part = [byte[]]::new($size)
        [Buffer]::BlockCopy($Data,$i,$part,0,$size)
        Publish-Object bechunk $part
    }
    return ('{0}:{1}:{2}' -f $Kind,$Data.Length,($parts -join ','))
}
function Read-Input([string]$Path,[int]$Limit) {
    Assert-BePlayerInput $Path
    $file = Get-Item -LiteralPath $Path
    if ($file.Length -gt $Limit) { throw "Oversized asset: $Path" }
    return ,([IO.File]::ReadAllBytes($file.FullName))
}
function Publish-Graph($Plan) {
    if ($GameSpeed) {
        $group = if ($night) { 'night' } else { $Plan.Default }
        $selected = $Plan.Slots[$group]
        if (!$selected -or !$selected['scene'] -or !$selected['texture'] -or !$selected['rgb']) {
            throw "Missing complete game group: $group"
        }
        if ($qualityHeader) { $qualityHeader }
        elseif ($particleHeader) { "BPK4:${Rollout}:${group}:${GameSpeed}:$particleHeader" }
        else { "BPK3:${Rollout}:${group}:${GameSpeed}" }
    } elseif ($qualityHeader) { $qualityHeader }
    else {
        "BPK2:$($Rollout):$($Plan.Default)"
    }
    $depths = @{}
    foreach ($item in $Plan.Assets.GetEnumerator()) {
        $leaf = $item.Value
        if ($leaf.Type -eq 'rgb') {
            $bytes = [Convert]::FromHexString($leaf.Value)
        } else {
            $bytes = Read-Input $leaf.Path $leaf.Limit
            if ([Convert]::ToHexStringLower([SHA256]::HashData($bytes)) -cne $leaf.Digest) {
                throw "Cooked asset changed: $($item.Key)"
            }
        }
        $depth = 0
        $row = Publish-Asset $leaf.Kind $bytes ([ref]$depth)
        $depths[$item.Key] = $depth
        "A:$($item.Key):$row"
    }
    # Validate even a non-default package. No need to read or expand payloads twice.
    foreach ($item in $Plan.Packages.GetEnumerator()) {
        $slots = $Plan.Slots[$item.Key]
        if ($slots['scene'] -and $slots['texture'] -and $depths[$slots.scene] -gt $depths[$slots.texture]) {
            throw "Missing texture layer in package $($item.Key)"
        }
        "P:$($item.Key):$($item.Value -join ',')"
    }
}
$lock = [IO.File]::Open((Join-Path $dir '.publish.lock'), 'OpenOrCreate', 'Write', 'None')
try {
    $index = Join-Path $dir 'bundle.txt'
    $previous = $null
    if ([IO.File]::Exists($index)) {
        $previous = $ascii.GetString((Read-Input $index 192))
        if ($previous -cnotmatch '\A(BE4:([1-9][0-9]{0,9}):[a-f0-9]{64}):([A-Za-z0-9+/]{86}==)\z') { throw 'Invalid prior BE4 index' }
        $sig = [Convert]::FromBase64String($Matches[3])
        if ([Convert]::ToBase64String($sig) -cne $Matches[3] -or !$Signer.VerifyData($ascii.GetBytes($signatureDomain+$Matches[1]),$sig,[HashAlgorithmName]::SHA256,[DSASignatureFormat]::IeeeP1363FixedFieldConcatenation)) { throw 'Release key mismatch' }
        if ([long]$Matches[2] -ge $Version) { throw 'Version must increase' }
    }
    if ($Graph) {
        $plan = & "$PSScriptRoot/cook-graph.ps1" -Graph $Graph -Cache $CookCache -Rebuild:$Rebuild
        $lines = @(Publish-Graph $plan)
        if ($settingsInputs.Count) {
            $current = & "$PSScriptRoot/player-identity.ps1" -Project $Project -RequireGraph
            if ($current.applicationId -cne $ApplicationId) { throw 'Project identity changed during publish' }
            $verified=$null
            $null=& "$PSScriptRoot/read-particle-settings.ps1" -Project $Project -Sprites:$sprites -Digest ([ref]$verified)
            if ($verified -cne $particleDigest) { throw 'Project particle settings changed during publish' }
            if ($verified) { $plan.Inputs[[IO.Path]::GetFullPath("$Project/assets/particles.json")]=$verified }
            foreach ($path in $settingsInputs.Keys) {
                if ((Get-FileHash -LiteralPath $path).Hash -cne $settingsInputs[$path]) { throw 'Project settings changed during publish' }
                $plan.Inputs[$path] = $settingsInputs[$path]
            }
        }
        if ($Inputs) { $Inputs.Value = $plan.Inputs }
        "$($lines[0].Substring(0,4)) cooked=$($plan.Cooked -join ',') reused=$($plan.Reused -join ',')"
    } else {
        $needed = $available = 0
        $lines = @(
            "BPK1:$Rollout"
            Publish-Asset BE1 ([Convert]::FromHexString($Rgb))
            Publish-Asset BE2 (Read-Input $Mesh 8650836) ([ref]$needed)
            Publish-Asset BE3 (Read-Input $Texture 16777228) ([ref]$available)
            if ($Audio) { Publish-Asset BE5 (Read-Input $Audio 6291456) }
        )
        if ($needed -gt $available) { throw 'Missing texture layer in fixed bundle' }
    }
    $bytes = $ascii.GetBytes(($lines -join [char]10))
    if ($bytes.Length -gt 262144 -or (!$Graph -and $bytes.Length -gt 8192)) { throw 'Oversized release catalog' }
    $catalog = Publish-Object becat $bytes
    if ($SkipUnchanged -and $previous -and $previous.Split(':')[2] -ceq $catalog) {
        "Unchanged BE4:$catalog"
        return
    }
    $message = 'BE4:{0}:{1}' -f $Version,$catalog
    $signature = $Signer.SignData($ascii.GetBytes($signatureDomain+$message),[HashAlgorithmName]::SHA256,[DSASignatureFormat]::IeeeP1363FixedFieldConcatenation)
    # A root is the only mutable object: it must become visible last.
    Write-ObjectFile 'bundle.txt' ($ascii.GetBytes($message + ':' + [Convert]::ToBase64String($signature)))
    "Published $message rollout=$Rollout"
} finally { $lock.Dispose() }
