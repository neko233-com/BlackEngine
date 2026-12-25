#requires -Version 7.5
# Terrain Studio focused gate: strict ownership, VM/native parity, one-line JSON
# CLI, baked editor-only PNG/JSON integrity, determinism and packaging boundary.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot
Push-Location $root
try {
    . ./scripts/guard.ps1
    $w = Get-Wang

    foreach ($entry in @('src/editor/TerrainStudio.wang', 'src/tools/TerrainStudioTool.wang', 'tests/TerrainStudio.test.wang')) {
        Invoke-BeProcess $w @('check', $entry, '--ownership') 90 -SlotWaitSeconds 30 | Out-Null
    }

    $vm = @(Invoke-BeProcess $w @('test', 'tests/TerrainStudio.test.wang', '-j', '1') 180 -SlotWaitSeconds 30) -join "`n"
    $vmMatches = [regex]::Matches($vm, 'result: (\d+) passed, 0 skipped, 0 failed, (\d+) total')
    if ($vmMatches.Count -ne 1 -or [int]$vmMatches[0].Groups[1].Value -ne 10 -or
        [int]$vmMatches[0].Groups[1].Value -ne [int]$vmMatches[0].Groups[2].Value) {
        throw "Terrain Studio VM suite incomplete: $vm"
    }
    $vmCount = [int]$vmMatches[0].Groups[1].Value

    $native = @(Invoke-BeProcess $w @('test', 'tests/TerrainStudio.test.wang', '-j', '1', '--native') 180 -SlotWaitSeconds 30) -join "`n"
    $nativeMatches = [regex]::Matches($native, 'native: (\d+) passed, 0 failed, 0 unsupported')
    if ($nativeMatches.Count -ne 1 -or [int]$nativeMatches[0].Groups[1].Value -ne 10) {
        throw "Terrain Studio native suite incomplete: $native"
    }
    $nativeCount = [int]$nativeMatches[0].Groups[1].Value

    function Invoke-StudioWrapper([string[]]$ToolArgs) {
        $raw = @(& pwsh -NoProfile -File ./tools/terrain-studio.ps1 @ToolArgs 2>&1 | Out-String)
        $text = ($raw -join "`n").Trim()
        if ($LASTEXITCODE -ne 0) { throw "wrapper failed ($LASTEXITCODE) for $($ToolArgs -join ' '): $text" }
        $lines = @($text -split "`r?`n" | Where-Object { $_.Trim().StartsWith('{') })
        if ($lines.Count -lt 1) { throw "wrapper produced no JSON: $text" }
        $json = $lines[$lines.Count - 1] | ConvertFrom-Json
        return [pscustomobject]@{ Text = $lines[$lines.Count - 1]; Json = $json; Output = $text }
    }

    function Assert-PngFile([string]$Path, [int]$ExpectedWidth = 0, [int]$ExpectedHeight = 0) {
        if (![IO.File]::Exists($Path)) { throw "Missing PNG: $Path" }
        $bytes = [IO.File]::ReadAllBytes($Path)
        if ($bytes.Length -le 64) { throw "Empty or truncated PNG: $Path" }
        $sig = [byte[]]@(137, 80, 78, 71, 13, 10, 26, 10)
        for ($i = 0; $i -lt 8; $i++) {
            if ($bytes[$i] -ne $sig[$i]) { throw "Invalid PNG signature: $Path" }
        }
        if ($ExpectedWidth -gt 0) {
            $width = ($bytes[16] * 16777216) + ($bytes[17] * 65536) + ($bytes[18] * 256) + $bytes[19]
            $height = ($bytes[20] * 16777216) + ($bytes[21] * 65536) + ($bytes[22] * 256) + $bytes[23]
            if ($width -ne $ExpectedWidth -or $height -ne $ExpectedHeight) {
                throw "Unexpected PNG size ${width}x${height}: $Path"
            }
        }
        return $bytes.Length
    }

    $work = Join-Path $root 'build/terrain-studio-gate'
    if (Test-Path -LiteralPath $work) {
        $owned = Get-Item -LiteralPath $work -Force
        if ($owned -isnot [IO.DirectoryInfo] -or ($owned.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Refusing to reuse unsafe gate directory: $work"
        }
        Remove-Item -LiteralPath $work -Recurse -Force
    }
    [void](New-Item -Path $work -ItemType Directory -Force)

    $catalog = Invoke-StudioWrapper @('list')
    if (!$catalog.Json.ok -or [int]$catalog.Json.preset_count -lt 8 -or
        !$catalog.Json.editor_only -or $catalog.Json.format -ne 'terrain-studio-assets/1') {
        throw "Invalid catalog JSON: $($catalog.Text)"
    }
    $names = @($catalog.Json.presets | ForEach-Object { $_.name })
    foreach ($required in @('meadow', 'volcano', 'valley', 'mesa', 'archipelago', 'snowpeak', 'desert', 'cavern')) {
        if ($names -cnotcontains $required) { throw "Missing built-in preset: $required" }
    }

    $bakeDir = Join-Path $work 'baked'
    $baked = Invoke-StudioWrapper @('bake', '-OutDir', $bakeDir)
    if (!$baked.Json.ok -or [int]$baked.Json.files -lt 32) { throw "Bake failed: $($baked.Text)" }
    $catalogPath = Join-Path $bakeDir 'catalog.json'
    $manifest = Get-Content -LiteralPath $catalogPath -Raw | ConvertFrom-Json
    if ($manifest.format -ne 'terrain-studio-assets/1' -or !$manifest.editor_only) {
        throw "Baked catalog schema mismatch"
    }
    $pngCount = 0
    $jsonCount = 0
    foreach ($entry in $manifest.files) {
        $full = Join-Path $bakeDir $entry.name
        $bytes = [IO.File]::ReadAllBytes($full)
        if ($bytes.Length -ne [int]$entry.bytes) { throw "Baked size mismatch: $($entry.name)" }
        $hash = (Get-FileHash -LiteralPath $full -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($hash -ne $entry.sha256) { throw "Baked SHA256 mismatch: $($entry.name)" }
        if ($entry.name.EndsWith('.png')) {
            Assert-PngFile $full | Out-Null
            $pngCount++
        } elseif ($entry.name.EndsWith('.json')) {
            $terrain = Get-Content -LiteralPath $full -Raw | ConvertFrom-Json
            if ($terrain.format -ne 'blackengine.terrain/1' -or $terrain.height_encoding -ne 'Q16') {
                throw "Invalid terrain JSON format: $($entry.name)"
            }
            $jsonCount++
        }
    }
    if ($pngCount -ne 24 -or $jsonCount -ne 8) {
        throw "Unexpected baked file mix: png=$pngCount json=$jsonCount"
    }

    $validated = Invoke-StudioWrapper @('validate', '-Json', $catalogPath)
    if (!$validated.Json.ok -or [int]$validated.Json.files -ne 32 -or [int]$validated.Json.presets -ne 8) {
        throw "Catalog validate failed: $($validated.Text)"
    }

    $newA = Join-Path $work 'new-a'
    $newB = Join-Path $work 'new-b'
    $r1 = Invoke-StudioWrapper @('new', '-Profile', 'dunes', '-Width', '32', '-Height', '24', '-Seed', '9001', '-OutDir', $newA)
    $r2 = Invoke-StudioWrapper @('new', '-Profile', 'dunes', '-Width', '32', '-Height', '24', '-Seed', '9001', '-OutDir', $newB)
    if (!$r1.Json.ok -or !$r2.Json.ok -or $r1.Json.hash -ne $r2.Json.hash -or
        $r1.Json.height_sha256 -ne $r2.Json.height_sha256 -or
        $r1.Json.splat_sha256 -ne $r2.Json.splat_sha256) {
        throw "New output is not deterministic: $($r1.Text) / $($r2.Text)"
    }
    Assert-PngFile (Join-Path $newA 'height.png') 32 24 | Out-Null
    Assert-PngFile (Join-Path $newA 'splat.png') 32 24 | Out-Null

    $terrainJson = Join-Path $newA 'terrain.json'
    $tValidate = Invoke-StudioWrapper @('validate', '-Json', $terrainJson)
    if (!$tValidate.Json.ok -or $tValidate.Json.kind -ne 'terrain' -or
        $tValidate.Json.hash -ne $r1.Json.hash) {
        throw "Terrain validate failed: $($tValidate.Text)"
    }

    $previewPath = Join-Path $work 'preview.png'
    $preview = Invoke-StudioWrapper @('preview', '-Json', $terrainJson, '-Out', $previewPath)
    if (!$preview.Json.ok -or $preview.Json.hash -ne $r1.Json.hash) {
        throw "Preview failed: $($preview.Text)"
    }
    Assert-PngFile $previewPath 32 24 | Out-Null

    # Editor-only packaging boundary: wrapper and tool refuse project assets/ path.
    $assetsPath = Join-Path $work 'project/assets'
    $rejected = @(& pwsh -NoProfile -File ./tools/terrain-studio.ps1 bake -OutDir $assetsPath 2>&1 | Out-String)
    $rejectedText = ($rejected -join "`n")
    if ($LASTEXITCODE -eq 0 -or !$rejectedText.Contains('Refusing to write built-in editor-only terrain assets')) {
        throw "Wrapper did not reject project assets/ path: $rejectedText"
    }
    $toolRejected = @(& $w run 'src/tools/TerrainStudioTool.wang' -- 'bake' $assetsPath 2>&1 | Out-String)
    $toolRejectedText = ($toolRejected -join "`n")
    if (!$toolRejectedText.Contains('editor-only assets cannot be written into a project assets/ path')) {
        throw "Tool did not reject project assets/ path: $toolRejectedText"
    }

    # Integrity gate: tamper one baked PNG and confirm validate rejects it.
    $tamperDir = Join-Path $work 'tamper'
    Copy-Item -LiteralPath $bakeDir -Destination $tamperDir -Recurse
    $sample = Join-Path $tamperDir 'meadow.preview.png'
    $rawBytes = [IO.File]::ReadAllBytes($sample)
    $rawBytes[64] = $rawBytes[64] -bxor 255
    [IO.File]::WriteAllBytes($sample, $rawBytes)
    $tamperResult = @(& pwsh -NoProfile -File ./tools/terrain-studio.ps1 validate -Json (Join-Path $tamperDir 'catalog.json') 2>&1 | Out-String)
    $tamperText = ($tamperResult -join "`n")
    if (!$tamperText.Contains('sha256 mismatch')) {
        throw "Tampered catalog was not rejected: $tamperText"
    }

    # Hash tamper gate on a standalone terrain JSON.
    $text = Get-Content -LiteralPath $terrainJson -Raw
    $badJson = Join-Path $work 'bad-terrain.json'
    Copy-Item -LiteralPath $terrainJson -Destination $badJson
    [IO.File]::WriteAllText($badJson, $text.Replace([string]$r1.Json.hash, '1'))
    $badResult = @(& pwsh -NoProfile -File ./tools/terrain-studio.ps1 validate -Json $badJson 2>&1 | Out-String)
    if (!(($badResult -join "`n").Contains('terrain hash mismatch'))) {
        throw "Tampered terrain hash was not rejected: $($badResult -join "`n")"
    }

    [ordered]@{
        ok = $true
        ownership = 3
        vm = $vmCount
        native = $nativeCount
        catalog_presets = [int]$catalog.Json.preset_count
        baked_files = [int]$baked.Json.files
        baked_pngs = $pngCount
        baked_jsons = $jsonCount
        baked_bytes = [int]$baked.Json.bytes
        new_hash = [string]$r1.Json.hash
        preview_png_bytes = (Assert-PngFile $previewPath 32 24)
        editor_only_rejected = $true
        tamper_rejected = $true
    } | ConvertTo-Json -Compress
} finally {
    Pop-Location
}
