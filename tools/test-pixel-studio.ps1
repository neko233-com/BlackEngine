#requires -Version 7.5
# Pixel Studio focused gate: strict ownership, VM/native parity, one-line JSON
# CLI, baked editor-only PNG integrity, tamper rejection and packaging boundary.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot
Push-Location $root
try {
    . ./scripts/guard.ps1
    $w = Get-Wang

    foreach ($entry in @('src/editor/PixelStudio.wang', 'src/tools/PixelStudioTool.wang', 'tests/PixelStudio.test.wang')) {
        Invoke-BeProcess $w @('check', $entry, '--ownership') 90 -SlotWaitSeconds 30 | Out-Null
    }

    $vm = @(Invoke-BeProcess $w @('test', 'tests/PixelStudio.test.wang', '-j', '1') 120 -SlotWaitSeconds 30) -join "`n"
    $vmMatches = [regex]::Matches($vm, 'result: (\d+) passed, 0 skipped, 0 failed, (\d+) total')
    if ($vmMatches.Count -ne 1 -or [int]$vmMatches[0].Groups[1].Value -ne 10 -or
        [int]$vmMatches[0].Groups[1].Value -ne [int]$vmMatches[0].Groups[2].Value) {
        throw "Pixel Studio VM suite incomplete: $vm"
    }
    $vmCount = [int]$vmMatches[0].Groups[1].Value

    $native = @(Invoke-BeProcess $w @('test', 'tests/PixelStudio.test.wang', '-j', '1', '--native') 180 -SlotWaitSeconds 30) -join "`n"
    $nativeMatches = [regex]::Matches($native, 'native: (\d+) passed, 0 failed, 0 unsupported')
    if ($nativeMatches.Count -ne 1 -or [int]$nativeMatches[0].Groups[1].Value -ne 10) {
        throw "Pixel Studio native suite incomplete: $native"
    }
    $nativeCount = [int]$nativeMatches[0].Groups[1].Value

    function Invoke-StudioWrapper([string[]]$ToolArgs) {
        $raw = @(& pwsh -NoProfile -File ./tools/pixel-studio.ps1 @ToolArgs 2>&1 | Out-String)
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

    $work = Join-Path $root 'build/pixel-studio-gate'
    if (Test-Path -LiteralPath $work) {
        $owned = Get-Item -LiteralPath $work -Force
        if ($owned -isnot [IO.DirectoryInfo] -or ($owned.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Refusing to reuse unsafe gate directory: $work"
        }
        Remove-Item -LiteralPath $work -Recurse -Force
    }
    [void](New-Item -Path $work -ItemType Directory -Force)

    $catalog = Invoke-StudioWrapper @('list')
    if (!$catalog.Json.ok -or $catalog.Json.palette_count -lt 8 -or $catalog.Json.brush_count -lt 8 -or
        $catalog.Json.sprite_count -lt 3 -or !$catalog.Json.editor_only) {
        throw "Invalid catalog JSON: $($catalog.Text)"
    }

    $bakeDir = Join-Path $work 'baked'
    $baked = Invoke-StudioWrapper @('bake', '-OutDir', $bakeDir)
    if (!$baked.Json.ok -or [int]$baked.Json.files -lt 22) { throw "Bake failed: $($baked.Text)" }
    $catalogPath = Join-Path $bakeDir 'catalog.json'
    $manifest = Get-Content -LiteralPath $catalogPath -Raw | ConvertFrom-Json
    if ($manifest.format -ne 'pixel-studio-assets/1' -or !$manifest.editor_only) {
        throw "Baked catalog schema mismatch"
    }
    $pngCount = 0
    foreach ($entry in $manifest.files) {
        $expected = Assert-PngFile (Join-Path $bakeDir $entry.name)
        if ($expected -ne [int]$entry.bytes) { throw "Baked size mismatch: $($entry.name)" }
        $hash = (Get-FileHash -LiteralPath (Join-Path $bakeDir $entry.name) -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($hash -ne $entry.sha256) { throw "Baked SHA256 mismatch: $($entry.name)" }
        $pngCount++
    }

    $validated = Invoke-StudioWrapper @('validate', '-Catalog', $catalogPath)
    if (!$validated.Json.ok -or [int]$validated.Json.files -ne $pngCount) {
        throw "Validate failed: $($validated.Text)"
    }

    $newPath = Join-Path $work 'new.png'
    $created = Invoke-StudioWrapper @('new', '-Out', $newPath, '-Width', '24', '-Height', '24', '-Palette', 'ice')
    if (!$created.Json.ok -or $created.Json.palette -ne 'ice') { throw "New failed: $($created.Text)" }
    Assert-PngFile $newPath 128 40 | Out-Null

    $demoA = Join-Path $work 'demo-a.png'
    $demoB = Join-Path $work 'demo-b.png'
    $r1 = Invoke-StudioWrapper @('demo', '-Out', $demoA, '-Variant', 'warm')
    $r2 = Invoke-StudioWrapper @('demo', '-Out', $demoB, '-Variant', 'warm')
    Assert-PngFile $demoA 24 24 | Out-Null
    Assert-PngFile $demoB 24 24 | Out-Null
    if ($r1.Json.sha256 -ne $r2.Json.sha256 -or $r1.Json.hash -ne $r2.Json.hash) {
        throw 'Demo output is not deterministic'
    }

    $preview = Invoke-StudioWrapper @('preview', '-Out', $demoA)
    if (!$preview.Json.ok -or !$preview.Json.png -or [int]$preview.Json.w -ne 24 -or [int]$preview.Json.h -ne 24) {
        throw "Preview failed: $($preview.Text)"
    }

    # Editor-only packaging boundary: wrapper refuses project assets/ path.
    $assetsPath = Join-Path $work 'project/assets'
    $rejected = @(& pwsh -NoProfile -File ./tools/pixel-studio.ps1 bake -OutDir $assetsPath 2>&1 | Out-String)
    $rejectedText = ($rejected -join "`n")
    if ($LASTEXITCODE -eq 0 -or !$rejectedText.Contains('Refusing to write built-in editor-only pixel assets')) {
        throw "Wrapper did not reject project assets/ path: $rejectedText"
    }
    $toolRejected = @(& $w run 'src/tools/PixelStudioTool.wang' -- 'bake' $assetsPath 2>&1 | Out-String)
    $toolRejectedText = ($toolRejected -join "`n")
    if (!$toolRejectedText.Contains('editor-only assets cannot be written into a project assets/ path')) {
        throw "Tool did not reject project assets/ path: $toolRejectedText"
    }

    # Integrity gate: tamper one baked PNG and confirm validate rejects it.
    $tamperDir = Join-Path $work 'tamper'
    Copy-Item -LiteralPath $bakeDir -Destination $tamperDir -Recurse
    $sample = Join-Path $tamperDir 'palette_fire.png'
    $rawBytes = [IO.File]::ReadAllBytes($sample)
    $rawBytes[64] = $rawBytes[64] -bxor 255
    [IO.File]::WriteAllBytes($sample, $rawBytes)
    $tamperResult = @(& pwsh -NoProfile -File ./tools/pixel-studio.ps1 validate -Catalog (Join-Path $tamperDir 'catalog.json') 2>&1 | Out-String)
    $tamperText = ($tamperResult -join "`n")
    if (!$tamperText.Contains('sha256 mismatch')) {
        throw "Tampered catalog was not rejected: $tamperText"
    }

    [ordered]@{
        ok = $true
        ownership = 3
        vm = $vmCount
        native = $nativeCount
        catalog_palettes = [int]$catalog.Json.palette_count
        catalog_brushes = [int]$catalog.Json.brush_count
        baked_files = $pngCount
        baked_bytes = [int]$baked.Json.bytes
        new_png_bytes = (Assert-PngFile $newPath 128 40)
        demo_sha256 = $r1.Json.sha256
        editor_only_rejected = $true
        tamper_rejected = $true
    } | ConvertTo-Json -Compress
} finally {
    Pop-Location
}
