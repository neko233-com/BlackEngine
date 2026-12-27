#requires -Version 7.5
param(
    [string]$Scene = "$PSScriptRoot/../assets/player.scene.json",
    [string]$OutFile = "$PSScriptRoot/../build/player.bemesh",
    [switch]$Bem3,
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
            Invoke-BeProcess $wang @('run',"$PSScriptRoot/../src/tools/CookScene.wang") 300 -SlotWaitSeconds 30 -InputFile $inputFile | ForEach-Object {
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
        $modelRoot = $root
        $modelStage = $null
        try {
            if ($deps -imatch '\.pm[dx]\z') {
                # Keep the project GUID, .meta and dependency digests on the
                # source. Only the private, world-space cook uses derived GLBs.
                . "$PSScriptRoot/gltf-tool.ps1"
                $converter=Get-GltfInspectTool -Mmd
                $modelStage=New-BeRunCache
                $modelRoot=$modelStage.FullName
                $paths=[Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
                $derived=[Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
                foreach ($source in $deps) {
                    $relative=[IO.Path]::GetRelativePath($root,$source).Replace('\','/')
                    $modelName="mesh-$($paths.Count).glb"
                    $paths.Add($relative,$modelName)
                    $output=Join-Path $modelRoot $modelName
                    $digest=$digests[$relative]
                    if ($source -imatch '\.pm[dx]\z') {
                        $reason=''
                        try {
                            $digest=Invoke-BeProcess $converter @($source,'--static-glb',$digest,$output) 60 -SlotWaitSeconds 30 | ForEach-Object {
                                if (!$reason -and $_ -match 'Invalid MMD: (.+)$') { $reason=$Matches[1] }
                                $_
                            }
                        } catch {
                            if (!$reason) { $reason=$_.Exception.Message }
                            throw "Static MMD import rejected ($relative): $reason"
                        }
                        if ($digest -isnot [string] -or $digest -cnotmatch '^[0-9a-f]{64}$') { throw "Invalid static MMD conversion ($relative)" }
                    } else {
                        [IO.File]::Copy($source,$output)
                    }
                    $derived.Add($modelName,$digest)
                }
                foreach ($node in $doc.nodes) {
                    if ($node.Contains('meshIndex')) { $node.mesh=$paths[$node.mesh] }
                }
                $doc.digests=$derived
            } else { $doc.digests=$digests }
            $errors = $doc | ConvertTo-Json -Compress -Depth 8 | & node "$PSScriptRoot/model-import.mjs" $modelRoot $tmp 2>&1
            $modelExit=$LASTEXITCODE
        } finally {
            if ($modelStage) { Close-BeRunCache $modelStage }
        }
        if ($modelExit) {
            $reason = $errors | Where-Object { "$_" -match '^Error: GLB:' } | Select-Object -First 1
            if (!$reason) { $reason = $errors | Select-Object -First 1 }
            throw "GLB import failed: $reason"
        }
    }
    $n = ((Get-Item -LiteralPath $tmp).Length/4 - 21 - $prefix)/33
    if ($n -lt 1 -or $n -gt 1048576 -or $n % 1) { throw 'Invalid triangle count' }
    # Keep legacy BE2 byte identity where possible. Larger GLB/MMD instances
    # and explicit BEM3 exports use full-detail pages aligned to whole triangles.
    if ($Bem3 -or $n + $prefix/33 -gt 65536) {
        $converted = "$tmp.bem3"
        try {
            $source = [IO.File]::OpenRead($tmp)
            try {
                $writer = [IO.BinaryWriter]::new([IO.File]::Open($converted,'CreateNew','Write','None'))
                try {
                    $page = 2048
                    $writer.Write([Text.Encoding]::ASCII.GetBytes('BEM3'))
                    $writer.Write([int]1)
                    $writer.Write([int]($prefix -ne 0))
                    $writer.Write([int][Math]::Ceiling($n / $page))
                    $writer.Write([int]$n)
                    $buffer = [byte[]]::new($page*132)
                    $writer.Write([int]0)
                    $header = (21+$prefix)*4
                    $source.ReadExactly($buffer,0,$header)
                    $writer.Write($buffer,0,$header)
                    for ($first=0; $first -lt $n; $first+=$page) {
                        $count = [Math]::Min($page,[int]($n-$first))
                        $writer.Write([int]$count)
                        $source.ReadExactly($buffer,0,$count*132)
                        $writer.Write($buffer,0,$count*132)
                    }
                } finally { $writer.Dispose() }
            } finally { $source.Dispose() }
            [IO.File]::Move($converted,$tmp,$true)
        } finally { [IO.File]::Delete($converted) }
    }
    [IO.File]::Move($tmp, $dest, $true)
    if ($null -ne $Dependencies) { $Dependencies.Value = $deps }
    "triangles=$n sha256=$((Get-FileHash -LiteralPath $dest).Hash) mesh=$dest"
} finally { [IO.File]::Delete($tmp) }
