#requires -Version 7.5
# The authoring cache is local, regenerable and never part of the release.
using namespace System.Collections.Generic
using namespace System.Security.Cryptography
param(
    [Parameter(Mandatory)][string]$Graph,
    [string]$Cache = "$PSScriptRoot/../build/graph-cache",
    [ValidateSet('android','ios','windows','linux','macos','web','wechat','douyin','taptap')][string]$Platform,
    [string]$AssetGroup,
    [string]$Project,
    [string]$AuditProfile,
    [switch]$Rebuild,
    [switch]$Inspect,
    [switch]$WideEmbeddedPng
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
if ($WideEmbeddedPng -and $Platform -cne 'windows') { throw 'WideEmbeddedPng is Windows-only' }
. "$PSScriptRoot/wang.ps1"
. "$PSScriptRoot/texture-source.ps1"
function File-Hash([string]$Path) {
    $stream = [IO.File]::Open($Path,'Open','Read','Read')
    try { return [Convert]::ToHexStringLower([SHA256]::HashData($stream)) }
    finally { $stream.Dispose() }
}
function Text-Hash([string]$Text) {
    return [Convert]::ToHexStringLower([SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($Text)))
}
# Include the Wang importer and its actual module tree, not unrelated demos.
function Add-Module([string]$Path, $Seen) {
    $path = [IO.Path]::GetFullPath($Path)
    if (!$Seen.Add($path)) { return }
    File-Hash $path
    foreach ($line in [IO.File]::ReadLines($path)) {
        if ($line -cmatch '^\s*import\s+"([^"]+\.wang)"') {
            Add-Module ([IO.Path]::Combine([IO.Path]::GetDirectoryName($path),$Matches[1])) $Seen
        }
    }
}
function Recipe([string]$Type) {
    if (!$recipes.ContainsKey($Type)) {
        $tools = @(
            'graph-cook/1'
            $Type
            File-Hash "$PSScriptRoot/cook-$Type.ps1"
            if ($Type -eq 'scene') {
                File-Hash (Get-Wang)
                File-Hash "$PSScriptRoot/read-scene.ps1"
                File-Hash "$PSScriptRoot/model-import.mjs"
                Add-Module "$PSScriptRoot/../src/tools/CookScene.wang" ([HashSet[string]]::new([StringComparer]::Ordinal))
            } elseif ($Type -eq 'texture') {
                Get-BeTextureRecipe
            } else {
                & node --version
                if ($LASTEXITCODE) { throw 'Node importer unavailable' }
                File-Hash "$PSScriptRoot/$Type-import.mjs"
            }
        )
        $recipes[$Type] = Text-Hash ($tools -join ':')
    }
    return $recipes[$Type]
}
function Input-Hash([string]$Path) {
    if (!$inputs.ContainsKey($Path)) { $inputs.Add($Path,(File-Hash $Path)) }
    return $inputs[$Path]
}
function Audio-Inputs([string]$Path) {
    if ([IO.FileInfo]::new($Path).Length -gt 131072) { throw 'Oversized audio bank source' }
    $doc = [Text.Json.JsonDocument]::Parse([IO.File]::ReadAllText($Path))
    try {
        $items = $doc.RootElement.GetProperty('clips')
        $field = 'wav'; $allowed = '\.wav\z'; $max = 2097152; $kind = 'WAV'
        if ($items.GetArrayLength() -notin 1..64) { throw "Invalid $kind count" }
        foreach ($item in $items.EnumerateArray()) {
            $entry = [Text.Json.JsonElement]::new()
            if (!$item.TryGetProperty($field,[ref]$entry)) { continue }
            $relative = $entry.GetString()
            if ($relative -notmatch $allowed) { throw "Invalid $kind dependency" }
            $p = [IO.Path]::GetDirectoryName($Path)
            foreach ($component in $relative.Split('/')) {
                if ($component -cnotmatch '\A[\p{L}\p{N}_-][\p{L}\p{N}_. -]*\z' -or $component -match '[. ]\z' -or
                    $component -match '\A(con|prn|aux|nul|com[1-9]|lpt[1-9])(\.|\z)') { throw "Invalid $kind dependency path" }
                $p = [IO.Path]::Combine($p,$component)
                if ([IO.File]::GetAttributes($p) -band [IO.FileAttributes]::ReparsePoint) { throw "No $kind links" }
            }
            if ([IO.FileInfo]::new($p).Length -gt $max) { throw "Oversized $kind" }
            $p
        }
    } finally { $doc.Dispose() }
}
function Cached-Output([string]$Path,[string]$Pointer,[int]$Limit) {
    if ($Rebuild -or ![IO.File]::Exists($Pointer) -or ![IO.File]::Exists($Path)) { return }
    $meta = [IO.FileInfo]::new($Pointer)
    $file = [IO.FileInfo]::new($Path)
    if (($meta.Attributes -bor $file.Attributes) -band [IO.FileAttributes]::ReparsePoint) { throw 'Unexpected cache link' }
    if ($meta.Length -ne 64 -or $file.Length -gt $Limit) { return }
    $digest = [IO.File]::ReadAllText($Pointer)
    if ($digest -cmatch '\A[a-f0-9]{64}\z' -and (File-Hash $Path) -ceq $digest) { return $digest }
}
function Cook-Snapshot([string]$Type,[string]$Source,[string]$Dest,[array]$Dependencies,[string]$Tint) {
    # Guard against a save during import poisoning the old recipe key. Even if
    # the final input check fails, the cached artifact came from these bytes.
    if ($Type -eq 'texture') {
        $files = @($Source)
        if ($Dependencies.Count) { $files=$Dependencies }
        . "$PSScriptRoot/texture-platform.ps1"
        $data = Get-BeRawLayers $files $inputs $base.FullName @{}
        if ((File-Hash $Source) -cne $inputs[$Source]) { throw "Source changed while cooking: $Source" }
        Write-BeTextureFile $Dest $data
        return
    }
    $tmp = [IO.Directory]::CreateTempSubdirectory('be-cook-')
    try {
        $root = [IO.Path]::GetDirectoryName($Source)
        foreach ($path in @($Source) + $Dependencies) {
            $copy = [IO.Path]::Combine($tmp.FullName,[IO.Path]::GetRelativePath($root,$path))
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($copy))
            if (![IO.File]::Exists($copy)) { [IO.File]::Copy($path,$copy) }
            if ((File-Hash $copy) -cne $inputs[$path]) { throw "Input changed before cook: $path" }
            if ($Type -eq 'scene' -and $path -cne $Source -and [IO.File]::Exists("$path.meta")) {
                $sidecar=Get-Item -LiteralPath "$path.meta" -Force
                if($sidecar.LinkType -or $sidecar.Length -gt 1024){throw 'Invalid model sidecar'}
                [IO.File]::Copy($sidecar.FullName,"$copy.meta")
            }
        }
        $arg = @{OutFile=$Dest; $Type=[IO.Path]::Combine($tmp.FullName,[IO.Path]::GetFileName($Source))}
        if ($Tint) { $arg.Tint=$Tint }
        & "$PSScriptRoot/cook-$Type.ps1" @arg | Out-Null
    } finally {
        $item = Get-Item -LiteralPath $tmp.FullName
        if ($item.Parent.FullName -eq [IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetTempPath()) -and
            $item.Name.StartsWith('be-cook-') -and !$item.LinkType) {
            Remove-Item -LiteralPath $item.FullName -Recurse -Force
        }
    }
}
$inputs = [Dictionary[string,string]]::new([StringComparer]::Ordinal)
$recipes = @{}
$extensions = @{scene='bemesh'; texture='betex'; audio='beaudio'}
$limits = @{scene=138674680; texture=16777228; audio=6291456}
if ($WideEmbeddedPng) { $limits.texture=33554444 }
$source = (Get-Item -LiteralPath $Graph).FullName
if ([IO.FileInfo]::new($source).Length -gt 262144 -or [IO.File]::GetAttributes($source) -band [IO.FileAttributes]::ReparsePoint) {
    throw 'Invalid graph source'
}
Assert-BePlayerInput $source
$null = Input-Hash $source
if ($Project) {
    if (!$Platform -or $source -cne [IO.Path]::GetFullPath("$Project/assets/game.graph.json",$PWD.Path)) { throw 'Expected the player project graph' }
    $options=@{}
    if ($AuditProfile) {$options.AuditProfile=$AuditProfile}
    $plan=& "$PSScriptRoot/project-graph.ps1" -Project $Project -AssetGroup $AssetGroup @options
    if($AuditProfile -and $plan.Audit.replaced -ne $plan.Audit.declared){throw 'Player requires a graph-only audit selection'}
} else {
    $plan = & "$PSScriptRoot/read-graph.ps1" -Graph $source -AssetGroup $AssetGroup
}
$base = [IO.Directory]::CreateDirectory($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Cache))
if ($base.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Unexpected cache link' }
$misses = [List[string]]::new()
$hits = [List[string]]::new()
function Cook-Leaf($leaf,[string]$Id,[string]$Tint) {
    $type = $leaf.Type
    if ($type -eq 'rgb') { return }
    if ($Platform -and $type -eq 'texture') {
        $hashes=$null
        $r=& "$PSScriptRoot/cook-texture.ps1" -Texture $leaf.Value -Platform $Platform -Cache (Join-Path $base.FullName 'textures') -Rebuild:$Rebuild -CacheOnly -PassThru -SourceHashes ([ref]$hashes) -WideEmbeddedPng:$WideEmbeddedPng
        $leaf.Path=$r.path;$leaf.Digest=$r.sha256.ToLowerInvariant();$leaf.Limit=$limits.texture
        $plan.TextureCook=$r
        if($r.cacheHit){$hits.Add($Id)}else{$misses.Add($Id)}
        foreach ($pair in $hashes.GetEnumerator()) { $inputs.TryAdd($pair.Key,$pair.Value) | Out-Null }
        return
    }
    $deps = @()
    if ($type -eq 'scene') {
        $null = & "$PSScriptRoot/read-scene.ps1" -Scene $leaf.Value -Dependencies ([ref]$deps)
    } elseif ($type -eq 'texture') {
        $slices = @(Get-BeTextureSources $leaf.Value (Input-Hash $leaf.Value))
        if ($slices.Count -gt 1) { $deps=$slices }
    } elseif ($type -eq 'audio' -and $leaf.Value -match '\.json\z') {
        $deps = @(Audio-Inputs $leaf.Value)
    }
    foreach ($dep in $deps) { Assert-BePlayerInput $dep }
    $parts = @(
        Recipe $type
        if($Tint){$Tint}
        [IO.Path]::GetExtension($leaf.Value).ToLowerInvariant()
        Input-Hash $leaf.Value
        foreach ($dep in $deps) {
            [IO.Path]::GetExtension($dep).ToLowerInvariant()
            Input-Hash $dep
        }
    )
    $key = Text-Hash ($parts -join ':')
    $dest = Join-Path $base.FullName "$key.$($extensions[$type])"
    $pointer = "$dest.sha256"
    $digest = Cached-Output $dest $pointer $limits[$type]
    if (!$digest) {
        $misses.Add($Id)
        Cook-Snapshot $type $leaf.Value $dest $deps $Tint
        $digest = File-Hash $dest
        $temp = "$pointer.$([guid]::NewGuid()).tmp"
        try {
            [IO.File]::WriteAllText($temp,$digest)
            [IO.File]::Move($temp,$pointer,$true)
        } finally { [IO.File]::Delete($temp) }
    } else { $hits.Add($Id) }
    $leaf.Path = $dest
    $leaf.Digest = $digest
    $leaf.Limit = $limits[$type]
}
if ($Platform) {
    # Mini-game exporters consume the source scene directly.
    $sourceScene=$Platform -in 'wechat','douyin','taptap'
    foreach ($type in 'scene','audio','texture') {
        if ($sourceScene -and $type -eq 'scene') {continue}
        $id=$plan.Slots[$plan.Group][$type]
        if (!$id) {continue}
        $tint=if($type -eq 'scene'){$plan.Selected.rgb}
        Cook-Leaf $plan.Assets[$id] $id $tint
    }
    if(!$sourceScene -and $Project -and ($plan.Selected.scene -cne $plan.MainScene -or $plan.Selected.rgb -cne $plan.MainTint)){
        $main=@{Type='scene';Value=$plan.MainScene}
        Cook-Leaf $main 'main.scene' $plan.MainTint
        $plan.MainCooked=$main.Path
    }
} else {
    foreach ($item in $plan.Assets.GetEnumerator()) {Cook-Leaf $item.Value $item.Key ''}
}
foreach ($kv in $inputs.GetEnumerator()) {
    if ((File-Hash $kv.Key) -cne $kv.Value) { throw "Source changed while cooking: $($kv.Key)" }
}
$plan.Cooked = $misses.ToArray()
$plan.Reused = $hits.ToArray()
$plan.Inputs = $inputs
if ($Inspect) { "cooked=$($misses -join ',') reused=$($hits -join ',') nodes=$($plan.Assets.psbase.Count+$plan.Packages.psbase.Count)" }
else { $plan }
