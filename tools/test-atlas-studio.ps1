#requires -Version 7.5
# Atlas Studio headless gate: strict ownership, VM/native parity, editor-only
# bake, DC static atlas optimization, animation compose/slice round-trip,
# TexturePacker JSON export, determinism and runtime packaging boundary.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot
Push-Location $root
try {
    . ./scripts/guard.ps1
    $w = Get-Wang

    foreach ($src in @('src/editor/AtlasStudio.wang', 'src/tools/AtlasStudioTool.wang', 'tests/AtlasStudio.test.wang')) {
        Invoke-BeProcess $w @('check', $src, '--ownership') 90 -SlotWaitSeconds 30 | Out-Null
    }

    $vm = @(Invoke-BeProcess $w @('test', 'tests/AtlasStudio.test.wang', '--strict', '-j', '1') 360 -SlotWaitSeconds 30) -join "`n"
    $vmMatch = [regex]::Match($vm, 'result: (\d+) passed, 0 skipped, 0 failed, (\d+) total')
    if (!$vmMatch.Success -or [int]$vmMatch.Groups[1].Value -ne 21 -or
        [int]$vmMatch.Groups[1].Value -ne [int]$vmMatch.Groups[2].Value) {
        throw "Atlas Studio VM suite failed: $vm"
    }
    $vmCount = [int]$vmMatch.Groups[1].Value

    $native = @(Invoke-BeProcess $w @('test', 'tests/AtlasStudio.test.wang', '--strict', '--native', '-j', '1') 360 -SlotWaitSeconds 30) -join "`n"
    $nativeMatch = [regex]::Match($native, 'native: (\d+) passed, 0 failed, 0 unsupported')
    if (!$nativeMatch.Success -or [int]$nativeMatch.Groups[1].Value -ne 21) {
        throw "Atlas Studio native suite failed: $native"
    }
    $nativeCount = [int]$nativeMatch.Groups[1].Value

    $built = Invoke-BeBuildBin -Wang $w -Entry (Join-Path $root 'src/tools/AtlasStudioTool.wang') `
        -OutDir (Join-Path $root 'build/atlas-studio') -Root $root `
        -ExtraArgs @('--backend', 'native', '--no-plugins') -RequireOwnership `
        -SlotWaitSeconds 30 -TimeoutSeconds 300
    $exe = $built.Exe.FullName

    function Invoke-Cli([string[]]$CliArgs) {
        $line = (@(Invoke-BeProcess $exe $CliArgs 240 -SlotWaitSeconds 30) -join "`n").Trim()
        if ($line -notmatch '^\{') { throw "CLI produced non-JSON: $line" }
        $obj = $line | ConvertFrom-Json -AsHashtable -DateKind String
        if (!$obj.ok) { throw "CLI failed ($($CliArgs -join ' ')): $line" }
        return $obj
    }

    function Invoke-Wrapper([string[]]$ToolArgs) {
        $raw = @(& pwsh -NoProfile -File ./tools/atlas-studio.ps1 @ToolArgs 2>&1 | Out-String)
        $text = ($raw -join "`n").Trim()
        if ($LASTEXITCODE -ne 0) { throw "wrapper failed ($LASTEXITCODE) for $($ToolArgs -join ' '): $text" }
        $lines = @($text -split "`r?`n" | Where-Object { $_.Trim().StartsWith('{') })
        if ($lines.Count -lt 1) { throw "wrapper produced no JSON: $text" }
        return $lines[$lines.Count - 1] | ConvertFrom-Json -AsHashtable -DateKind String
    }

    function Assert-Png([string]$Path, [int]$ExpectedW = 0, [int]$ExpectedH = 0) {
        if (![IO.File]::Exists($Path)) { throw "Missing PNG: $Path" }
        $bytes = [IO.File]::ReadAllBytes($Path)
        if ($bytes.Length -le 64) { throw "Empty or truncated PNG: $Path" }
        $sig = [byte[]]@(137, 80, 78, 71, 13, 10, 26, 10)
        for ($i = 0; $i -lt 8; $i++) {
            if ($bytes[$i] -ne $sig[$i]) { throw "Invalid PNG signature: $Path" }
        }
        if ($ExpectedW -gt 0) {
            $width = ($bytes[16] * 16777216) + ($bytes[17] * 65536) + ($bytes[18] * 256) + $bytes[19]
            $height = ($bytes[20] * 16777216) + ($bytes[21] * 65536) + ($bytes[22] * 256) + $bytes[23]
            if ($width -ne $ExpectedW -or $height -ne $ExpectedH) {
                throw "Unexpected PNG size ${width}x${height}: $Path"
            }
        }
        return $bytes.Length
    }

    $catalog = Invoke-Cli @('catalog')
    if ($catalog.count -lt 24 -or $catalog.palettes -lt 4 -or !$catalog.editorOnly) {
        throw "Catalog mismatch: $($catalog | ConvertTo-Json -Compress)"
    }
    $sampleCount = [int]$catalog.count
    $frameCount = [int]$catalog.frames
    $paletteCount = [int]$catalog.palettes

    $bake = Invoke-Cli @('bake', 'editor/atlas-assets')
    if ($bake.samples -ne $sampleCount -or $bake.palettes -ne $paletteCount -or $bake.sheets -ne 5) {
        throw "Bake mismatch: $($bake | ConvertTo-Json -Compress)"
    }
    $cat = Get-Content -LiteralPath (Join-Path $root 'editor/atlas-assets/catalog.json') -Raw | ConvertFrom-Json -AsHashtable -DateKind String
    if ($cat.format -cne 'blackengine.atlas-catalog/1' -or !$cat.editorOnly -or
        $cat.samples.Count -ne $sampleCount -or $cat.categories.Count -ne 5 -or $cat.palettes.Count -ne $paletteCount) {
        throw 'Baked catalog.json schema or counts mismatch'
    }
    $pngCount = 0
    foreach ($entry in $cat.categories) {
        $pngPath = Join-Path $root "editor/atlas-assets/$($entry.sheet)"
        $jsonPath = Join-Path $root "editor/atlas-assets/$($entry.atlas)"
        Assert-Png $pngPath ([int]$entry.w) ([int]$entry.h) | Out-Null
        $pngCount++
        $sheet = Get-Content -LiteralPath $jsonPath -Raw | ConvertFrom-Json -AsHashtable -DateKind String
        if ($sheet.format -cne 'blackengine.atlas/1' -or $sheet.count -ne $entry.frames) {
            throw "Baked sheet JSON mismatch: $($entry.atlas)"
        }
        $v = Invoke-Cli @('validate', "editor/atlas-assets/$($entry.atlas)")
        if ($v.hash -ne $entry.hash) { throw "Baked sheet hash mismatch: $($entry.atlas)" }
    }
    foreach ($pal in $cat.palettes) {
        Assert-Png (Join-Path $root "editor/atlas-assets/$($pal.file)") 96 8 | Out-Null
        $pngCount++
    }
    if (![IO.File]::Exists((Join-Path $root 'editor/atlas-assets/README.md'))) {
        throw 'Baked editor-only README missing'
    }

    $work = 'build/atlas-studio-gate'
    $workAbs = Join-Path $root $work
    if (Test-Path -LiteralPath $workAbs) {
        $item = Get-Item -LiteralPath $workAbs -Force
        if ($item -isnot [IO.DirectoryInfo] -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Refusing unsafe gate directory: $workAbs"
        }
        Remove-Item -LiteralPath $workAbs -Recurse -Force
    }
    [void](New-Item -Path $workAbs -ItemType Directory -Force)

    $inputJson = @{
        format = 'blackengine.atlas-input/1'
        sprites = @(
            @{ name = 'tile_grass' }, @{ name = 'tile_stone' }, @{ name = 'tile_water' },
            @{ name = 'ui_coin' }, @{ name = 'ui_coin_copy'; sample = 'ui_coin' },
            @{ name = 'wide_1'; w = 48; h = 16 }, @{ name = 'tall_2'; w = 16; h = 48 },
            @{ name = 'extra_3'; w = 24; h = 24 }, @{ name = 'extra_4'; w = 24; h = 24 }
        )
    } | ConvertTo-Json -Depth 6 -Compress
    [IO.File]::WriteAllText((Join-Path $workAbs 'input.json'), $inputJson, [Text.UTF8Encoding]::new($false))

    $packed = Invoke-Cli @('pack', "$work/input.json", "$work/packed", '256', '2')
    Assert-Png (Join-Path $workAbs 'packed/atlas.png') ([int]$packed.w) ([int]$packed.h) | Out-Null
    $packedVal = Invoke-Cli @('validate', "$work/packed/atlas.json")
    if ($packedVal.count -ne 9 -or $packedVal.hash -ne $packed.hash) { throw 'Pack/validate mismatch' }
    $preview = Invoke-Cli @('preview', "$work/packed/atlas.json", "$work/packed/atlas.png", "$work/preview.png", '2')
    Assert-Png (Join-Path $workAbs 'preview.png') ([int]$preview.w) ([int]$preview.h) | Out-Null

    $optA = Invoke-Cli @('optimize', "$work/input.json", "$work/opt-a", '256', '256',
        'maxrects-bssf', 'height', '1', '1', '0', '2', '1', '1', '0')
    $optB = Invoke-Cli @('optimize', "$work/input.json", "$work/opt-b", '256', '256',
        'maxrects-bssf', 'height', '1', '1', '0', '2', '1', '1', '0')
    if ($optA.hash -ne $optB.hash -or $optA.dedupSaved -lt 1 -or $optA.dedupBytes -le 0) {
        throw "Optimize determinism or dedup failed: $($optA | ConvertTo-Json -Compress)"
    }
    $aBytes = [IO.File]::ReadAllBytes((Join-Path $workAbs 'opt-a/atlas.png'))
    $bBytes = [IO.File]::ReadAllBytes((Join-Path $workAbs 'opt-b/atlas.png'))
    if ($aBytes.Length -ne $bBytes.Length) { throw 'Optimize PNG byte length mismatch' }
    for ($i = 0; $i -lt $aBytes.Length; $i++) {
        if ($aBytes[$i] -ne $bBytes[$i]) { throw "Optimize PNG byte mismatch at $i" }
    }
    Assert-Png (Join-Path $workAbs 'opt-a/atlas.png') 256 ([int]$optA.pages * 256) | Out-Null
    $optVal = Invoke-Cli @('validate', "$work/opt-a/atlas.json")
    if ($optVal.extrude -ne 2 -or $optVal.algorithm -cne 'maxrects-bssf') {
        throw "Optimize metadata mismatch: $($optVal | ConvertTo-Json -Compress)"
    }
    $optDoc = Get-Content -LiteralPath (Join-Path $workAbs 'opt-a/atlas.json') -Raw | ConvertFrom-Json -AsHashtable -DateKind String
    $aliasCount = @($optDoc.frames | Where-Object { $_.alias -ne '' }).Count
    if ($aliasCount -ne [int]$optA.dedupSaved) { throw 'Alias count mismatch in optimized atlas' }

    $shelf = Invoke-Cli @('optimize', "$work/input.json", "$work/opt-shelf", '256', '256',
        'shelf', 'area', '0', '0', '0', '0', '0', '0', '0')
    $shelfVal = Invoke-Cli @('validate', "$work/opt-shelf/atlas.json")
    if ($shelfVal.algorithm -cne 'shelf' -or $shelfVal.count -ne 9) { throw 'Shelf optimize mismatch' }

    $square = Invoke-Cli @('optimize', "$work/input.json", "$work/opt-square", '256', '256',
        'maxrects-bssf', 'height', '1', '1', '1', '0', '1', '1', '0')
    $squareDoc = Get-Content -LiteralPath (Join-Path $workAbs 'opt-square/atlas.json') -Raw | ConvertFrom-Json -AsHashtable -DateKind String
    if ($squareDoc.w -ne $squareDoc.h -or ($squareDoc.w -band ($squareDoc.w - 1)) -ne 0) {
        throw 'Square/POT optimize dimensions invalid'
    }
    Invoke-Cli @('validate', "$work/opt-square/atlas.json") | Out-Null

    $rotInput = @{
        format = 'blackengine.atlas-input/1'
        sprites = @(@{ name = 'r1'; w = 32; h = 16 }, @{ name = 'r2'; w = 32; h = 16 })
    } | ConvertTo-Json -Depth 6 -Compress
    [IO.File]::WriteAllText((Join-Path $workAbs 'rot-input.json'), $rotInput, [Text.UTF8Encoding]::new($false))
    $rot = Invoke-Cli @('optimize', "$work/rot-input.json", "$work/opt-rot", '64', '64',
        'maxrects-bssf', 'height', '1', '0', '0', '0', '0', '1', '0')
    $rotDoc = Get-Content -LiteralPath (Join-Path $workAbs 'opt-rot/atlas.json') -Raw | ConvertFrom-Json -AsHashtable -DateKind String
    if (@($rotDoc.frames | Where-Object { $_.rotated }).Count -lt 1) { throw 'Rotation was never used' }
    Invoke-Cli @('validate', "$work/opt-rot/atlas.json") | Out-Null

    $multi = Invoke-Cli @('optimize', "$work/input.json", "$work/opt-multi", '64', '64',
        'maxrects-bssf', 'height', '0', '1', '0', '0', '1', '1', '1')
    if ($multi.pages -lt 2) { throw "Multi-page expected >=2 pages, got $($multi.pages)" }
    for ($p = 0; $p -lt [int]$multi.pages; $p++) {
        Assert-Png (Join-Path $workAbs "opt-multi/atlas_$p.png") | Out-Null
        Invoke-Cli @('validate', "$work/opt-multi/atlas_$p.json") | Out-Null
    }
    if (![IO.File]::Exists((Join-Path $workAbs 'opt-multi/manifest.json'))) {
        throw 'Multi-page manifest missing'
    }

    $animJson = @{
        format = 'blackengine.atlas-anim-input/1'
        fps = 12; columns = 2; padding = 2
        frames = @(
            @{ name = 'walk_00'; w = 16; h = 16 },
            @{ name = 'walk_01'; w = 16; h = 16 },
            @{ name = 'walk_02'; w = 16; h = 16 },
            @{ name = 'walk_03'; w = 16; h = 16 }
        )
    } | ConvertTo-Json -Depth 6 -Compress
    [IO.File]::WriteAllText((Join-Path $workAbs 'anim-input.json'), $animJson, [Text.UTF8Encoding]::new($false))
    $composed = Invoke-Cli @('compose-anim', "$work/anim-input.json", "$work/anim")
    if ($composed.frames -ne 4 -or $composed.fps -ne 12 -or $composed.durationTicks -ne 20 -or !$composed.loop) {
        throw "Compose animation mismatch: $($composed | ConvertTo-Json -Compress)"
    }
    Assert-Png (Join-Path $workAbs 'anim/anim.png') ([int]$composed.w) ([int]$composed.h) | Out-Null
    $animVal = Invoke-Cli @('validate', "$work/anim/anim.json")
    if (!$animVal.animation) { throw 'Composed animation metadata missing animation flag' }
    $sliced = Invoke-Cli @('slice-anim', "$work/anim/anim.json", "$work/anim/anim.png", "$work/sliced")
    if ($sliced.count -ne 4 -or $sliced.fps -ne 12 -or $sliced.durationTicks -ne 20) {
        throw "Slice animation mismatch: $($sliced | ConvertTo-Json -Compress)"
    }
    for ($f = 0; $f -lt 4; $f++) {
        Assert-Png (Join-Path $workAbs "sliced/frame_${f}_walk_0$f.png") 16 16 | Out-Null
    }
    $sliceManifest = Get-Content -LiteralPath (Join-Path $workAbs 'sliced/slice.json') -Raw | ConvertFrom-Json -AsHashtable -DateKind String
    if (@($sliceManifest.frames).Count -ne 4) { throw 'Slice manifest frame count mismatch' }

    $metaHash = Invoke-Cli @('export-meta', "$work/opt-a/atlas.json", "$work/tp-hash.json", 'hash')
    $metaArray = Invoke-Cli @('export-meta', "$work/opt-a/atlas.json", "$work/tp-array.json", 'array')
    if ($metaHash.format -cne 'hash' -or $metaArray.format -cne 'array') { throw 'export-meta format mismatch' }
    $tpHash = Get-Content -LiteralPath (Join-Path $workAbs 'tp-hash.json') -Raw | ConvertFrom-Json -AsHashtable -DateKind String
    $tpArray = Get-Content -LiteralPath (Join-Path $workAbs 'tp-array.json') -Raw | ConvertFrom-Json -AsHashtable -DateKind String
    if ($tpHash.frames.Count -ne 9 -or @($tpArray.frames).Count -ne 9) {
        throw 'TexturePacker hash/array frame count mismatch'
    }
    foreach ($tp in @($tpHash, $tpArray)) {
        if ($tp.meta.app -cne 'BlackEngine AtlasStudio' -or $tp.meta.version -cne '1.0.0' -or
            $tp.meta.scale -cne '1' -or $tp.meta.image -cne 'atlas.png' -or
            !$tp.meta.size.w -or !$tp.meta.size.h) {
            throw 'TexturePacker meta block mismatch'
        }
    }

    # PowerShell wrapper one-line JSON actions and editor-only guard.
    $listed = Invoke-Wrapper @('list')
    if (!$listed.ok -or !$listed.editorOnly -or $listed.count -ne $sampleCount) { throw 'Wrapper list mismatch' }
    $wrapped = Invoke-Wrapper @('optimize', '-InputFile', "$work/input.json", '-Out', "$work/opt-wrap",
        '-Width', '128', '-Height', '128', '-Algorithm', 'maxrects-bssf', '-Pot')
    if (!$wrapped.ok -or $wrapped.pages -lt 1) { throw 'Wrapper optimize mismatch' }
    Invoke-Wrapper @('validate', '-File', "$work/opt-wrap/atlas.json") | Out-Null
    Invoke-Wrapper @('export-meta', '-File', "$work/opt-wrap/atlas.json", '-Out', "$work/tp-wrap.json") | Out-Null
    Invoke-Wrapper @('pack', '-InputFile', "$work/input.json", '-Out', "$work/pack-wrap", '-Width', '256') | Out-Null
    Invoke-Wrapper @('compose-anim', '-InputFile', "$work/anim-input.json", '-Out', "$work/anim-wrap") | Out-Null
    Invoke-Wrapper @('slice-anim', '-File', "$work/anim-wrap/anim.json", '-AtlasPng', "$work/anim-wrap/anim.png", '-Out', "$work/slice-wrap") | Out-Null

    $rejectedBake = @(& pwsh -NoProfile -File ./tools/atlas-studio.ps1 bake -Out 'build/atlas-studio-gate/project/assets' 2>&1 | Out-String) -join "`n"
    if ($rejectedBake -notmatch 'assets/') { throw 'Wrapper allowed bake into runtime assets/' }
    $rejectedOpt = @(& pwsh -NoProfile -File ./tools/atlas-studio.ps1 optimize -InputFile "$work/input.json" -Out "$work/project/assets/opt" 2>&1 | Out-String) -join "`n"
    if ($rejectedOpt -notmatch 'assets/') { throw 'Wrapper allowed optimize into runtime assets/' }
    $rejectedCli = @(Invoke-BeProcess $exe @('bake', 'build/atlas-studio-gate/project/assets') 30 -SlotWaitSeconds 30) -join "`n"
    if ($rejectedCli -notmatch '"ok":false') { throw 'CLI allowed bake into runtime assets/' }

    # Runtime source modules must not reference the editor-only asset library.
    $runtimeHits = @(Get-ChildItem -LiteralPath (Join-Path $root 'src') -Recurse -Filter '*.wang' -File |
        Where-Object { $_.FullName -notmatch '/editor/' -and $_.FullName -notmatch '/tools/' } |
        Select-String -Pattern 'editor/atlas-assets/' -SimpleMatch)
    if ($runtimeHits.Count -gt 0) { throw 'Runtime source references editor/atlas-assets/' }

    [ordered]@{
        ok = $true; group = 'AI'; ownership = 3; vm = $vmCount; native = $nativeCount;
        samples = $sampleCount; frames = $frameCount; palettes = $paletteCount;
        bakedPngs = $pngCount; optimizedPages = [int]$multi.pages;
        dedupSaved = [int]$optA.dedupSaved; animationFrames = [int]$sliced.count;
        previewHash = $preview.hash; runtimeBoundary = $true
    } | ConvertTo-Json -Compress
} finally {
    Pop-Location
}
