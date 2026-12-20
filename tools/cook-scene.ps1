#requires -Version 7.5
param(
    [string]$Scene = "$PSScriptRoot/../assets/player.scene.json",
    [string]$OutFile = "$PSScriptRoot/../build/player.bemesh",
    [switch]$Independent,
    [ref]$Dependencies,
    [switch]$InspectGltf,
    [ValidatePattern('\A[0-9A-Fa-f]{6}\z')][string]$Tint
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/wang.ps1"
$wang = Get-Wang
$deps = @()
# Resolve the complete tree before splitting primitives and GLB instances.
$doc = & "$PSScriptRoot/read-scene.ps1" -Scene $Scene -Dependencies ([ref]$deps) -WorldSpace -InspectGltf:$InspectGltf
# Inactive GLBs still need source/mesh checks, but no geometry or material slots.
$allNodes = @($doc.nodes.Where({ $_.mesh -cne 'empty' }))
$doc.nodes = @($allNodes.Where({ $_.activeInHierarchy }))
if (!$doc.nodes.Count) { throw 'Scene requires at least one renderable node' }
if ($Tint) {
    foreach ($node in $doc.nodes) { if ($node.tint) { $node.color = [Convert]::ToInt32($Tint,16) } }
}
if ($Independent -and ($doc.nodes.layer -gt 1)) { throw 'Use live-graph.ps1 for multi-layer scenes' }
$root = (Get-Item -LiteralPath $Scene).DirectoryName
if ($deps.Count) {
    $digests = [Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
    foreach ($dep in $deps) {
        $name = [IO.Path]::GetRelativePath($root,$dep).Replace('\','/')
        $digests.Add($name,(Get-FileHash -LiteralPath $dep).Hash.ToLowerInvariant())
    }
    # Wang emits the camera, lighting, behavior and primitive triangles.
    # Keep imported vertices out of the Wang source and per-float text pipe.
    $doc.nodes = @($doc.nodes.Where({ !$_.Contains('meshIndex') }))
}
$dest = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutFile)
if (![BitConverter]::IsLittleEndian -or !($dest.EndsWith('.bemesh'))) { throw 'Requires little-endian build host and .bemesh output' }
[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest)) | Out-Null
$tmp = "$dest.$([guid]::NewGuid()).tmp"
try {
    $stream = [IO.BinaryWriter]::new([IO.File]::Open($tmp,'CreateNew','Write','None'))
    try {
        $prefix = if ($doc.Contains('behavior')) { 99 } else { 0 }
        $run = New-BeRunCache
        try {
            $inputFile = Join-Path $run.FullName 'scene.json'
            $doc | ConvertTo-Json -Compress -Depth 8 | Set-Content -LiteralPath $inputFile -Encoding utf8NoBOM
            Invoke-BeProcess $wang @('run',"$PSScriptRoot/../src/tools/CookScene.wang") 300 -InputFile $inputFile | ForEach-Object {
                $v = [float]::Parse($_,[Globalization.CultureInfo]::InvariantCulture)
                if ($prefix -and $stream.BaseStream.Position -eq 84) {
                    if ($v -ne -16777216) { throw 'Missing behavior data' }
                } elseif (![float]::IsFinite($v) -or [Math]::Abs($v) -gt 16777215) { throw 'Invalid geometry' }
                $stream.Write($v)
            }
        } catch { throw "Scene cook failed: $_" }
        finally { Close-BeRunCache $run }
    } finally { $stream.Dispose() }
    if ($deps.Count) {
        $doc.nodes = $allNodes
        $doc.digests = $digests
        $errors = $doc | ConvertTo-Json -Compress -Depth 8 | & node "$PSScriptRoot/model-import.mjs" $root $tmp 2>&1
        if ($LASTEXITCODE) {
            $reason = $errors | Where-Object { "$_" -match '^Error: GLB:' } | Select-Object -First 1
            if (!$reason) { $reason = $errors | Select-Object -First 1 }
            throw "GLB import failed: $reason"
        }
    }
    $n = ((Get-Item -LiteralPath $tmp).Length/4 - 21 - $prefix)/33
    if ($n -lt 1 -or $n -gt (65536-$prefix/33) -or $n % 1) { throw 'Invalid triangle count' }
    [IO.File]::Move($tmp, $dest, $true)
    if ($null -ne $Dependencies) { $Dependencies.Value = $deps }
    "triangles=$n sha256=$((Get-FileHash -LiteralPath $dest).Hash) mesh=$dest"
} finally { [IO.File]::Delete($tmp) }
