#requires -Version 7.5
# VFX Studio headless gate: strict ownership, VM/native parity, baked editor-only
# texture library, naming convention, preview determinism and runtime boundary.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Push-Location $root
try {
    . ./scripts/guard.ps1
    $w = Get-Wang
    $sources = @(
        'src/editor/VfxNaming.wang',
        'src/editor/VfxTextures.wang',
        'src/editor/VfxStudio.wang',
        'src/editor/Editor.wang',
        'src/tools/VfxStudioTool.wang',
        'scripts/kiri/editor-vfx-check.wang'
    )
    foreach ($src in $sources) {
        Invoke-BeProcess $w @('check', $src, '--ownership') 90 -SlotWaitSeconds 30 | Out-Null
    }
    $vm = @(Invoke-BeProcess $w @('test', 'tests/VfxStudio.test.wang', '--strict', '-j', '1') 180 -SlotWaitSeconds 30) -join "`n"
    $vm += "`n" + (@(Invoke-BeProcess $w @('test', 'tests/EditorVfxStudio.test.wang', '--strict', '-j', '1') 180 -SlotWaitSeconds 30) -join "`n")
    $native = @(Invoke-BeProcess $w @('test', 'tests/VfxStudio.test.wang', '--strict', '--native', '-j', '1') 180 -SlotWaitSeconds 30) -join "`n"
    $native += "`n" + (@(Invoke-BeProcess $w @('test', 'tests/EditorVfxStudio.test.wang', '--strict', '--native', '-j', '1') 180 -SlotWaitSeconds 30) -join "`n")
    if ($vm -notmatch 'result: 4 passed, 0 skipped, 0 failed, 4 total' -or
        $vm -notmatch 'result: 1 passed, 0 skipped, 0 failed, 1 total') { throw "VFX Studio VM suite failed: $vm" }
    $nativePassed = 0
    foreach ($m in [regex]::Matches($native, 'native: (\d+) passed, 0 failed, 0 unsupported')) {
        $nativePassed += [int]$m.Groups[1].Value
    }
    if ($nativePassed -ne 5) { throw "VFX Studio native suite incomplete: $native" }

    $built = Invoke-BeBuildBin -Wang $w -Entry (Join-Path $root 'src/tools/VfxStudioTool.wang') `
        -OutDir (Join-Path $root 'build/vfx-studio') -Root $root `
        -ExtraArgs @('--backend', 'native', '--no-plugins') -RequireOwnership `
        -SlotWaitSeconds 30 -TimeoutSeconds 300
    $exe = $built.Exe.FullName

    $catalog = @(Invoke-BeProcess $exe @('catalog') 60 -SlotWaitSeconds 30)[0] | ConvertFrom-Json -AsHashtable -DateKind String
    if (!$catalog.ok -or $catalog.count -ne 96 -or !$catalog.editorOnly) { throw 'VFX catalog mismatch' }
    @(Invoke-BeProcess $exe @('bake', 'editor/vfx-assets') 240 -SlotWaitSeconds 30)[0] | ConvertFrom-Json -AsHashtable -DateKind String | Out-Null
    $catPath = Join-Path $root 'editor/vfx-assets/catalog.json'
    $cat = Get-Content -LiteralPath $catPath -Raw | ConvertFrom-Json -AsHashtable -DateKind String
    if ($cat.count -ne 96 -or $cat.textures.Count -ne 96) { throw 'Baked texture catalog incomplete' }
    $pngs = @(Get-ChildItem -LiteralPath (Join-Path $root 'editor/vfx-assets/textures') -Filter '*.png' -File)
    if ($pngs.Count -ne 96) { throw "Expected 96 baked PNG sheets, got $($pngs.Count)" }
    foreach ($png in $pngs) {
        $head = [IO.File]::ReadAllBytes($png.FullName)[0..3]
        if ($head[0] -ne 0x89 -or $head[1] -ne 0x50 -or $head[2] -ne 0x4E -or $head[3] -ne 0x47) {
            throw "Invalid PNG: $($png.Name)"
        }
    }
    $presets = @(Get-ChildItem -LiteralPath (Join-Path $root 'editor/vfx-assets/presets') -Filter '*.prefab' -File)
    if ($presets.Count -ne 12) { throw "Expected 12 presets, got $($presets.Count)" }
    foreach ($p in $presets) {
        if ($p.Name -cnotmatch '\Avfx_(?:world|ui)_[a-z][a-z0-9_]{0,31}_[a-z0-9][a-z0-9]{0,31}\.prefab\z') {
            throw "Invalid preset naming: $($p.Name)"
        }
    }

    $newWorld = (@(Invoke-BeProcess $exe @('new', 'world', 'combat', 'hitspark', 'hitspark') 60 -SlotWaitSeconds 30) -join "`n") | ConvertFrom-Json -AsHashtable -DateKind String
    $newUi = (@(Invoke-BeProcess $exe @('new', 'ui', 'hud', 'coinburst', 'coinburst') 60 -SlotWaitSeconds 30) -join "`n") | ConvertFrom-Json -AsHashtable -DateKind String
    if ($newWorld.name -cne 'vfx_world_combat_hitspark.prefab' -or $newUi.name -cne 'vfx_ui_hud_coinburst.prefab') {
        throw 'VFX new naming mismatch'
    }
    $bad = @(Invoke-BeProcess $exe @('new', 'world', 'BAD', 'spark') 30 -SlotWaitSeconds 30) -join "`n"
    if ($bad -notmatch '"ok":false') { throw 'Invalid module was accepted' }
    $validated = (@(Invoke-BeProcess $exe @('validate', 'editor/vfx-assets/presets/vfx_world_combat_hitspark.prefab') 60 -SlotWaitSeconds 30)[0]) | ConvertFrom-Json -AsHashtable -DateKind String
    if (!$validated.ok -or $validated.space -cne 'world' -or $validated.runtimeBoundary) { throw 'Preset validation mismatch' }

    $projectRoot = 'build/vfx-studio-gate'
    $relOut = 'assets/vfx/world/combat/vfx_world_combat_hitspark.prefab'
    @(Invoke-BeProcess $exe @('export', 'editor/vfx-assets/presets/vfx_world_combat_hitspark.prefab', $projectRoot, $relOut) 180 -SlotWaitSeconds 30)[0] |
        ConvertFrom-Json -AsHashtable -DateKind String | Out-Null
    $exported = (@(Invoke-BeProcess $exe @('validate', "$projectRoot/$relOut") 60 -SlotWaitSeconds 30)[0]) | ConvertFrom-Json -AsHashtable -DateKind String
    if (!$exported.ok -or !$exported.runtimeBoundary) { throw 'Exported prefab still references editor-only textures' }
    $bakedTex = Join-Path $root "$projectRoot/assets/vfx/textures/vfx_tex_spark_01.png"
    if (![IO.File]::Exists($bakedTex)) { throw 'Baked project texture missing' }

    $previewA = (@(Invoke-BeProcess $exe @('preview', 'editor/vfx-assets/presets/vfx_world_combat_hitspark.prefab', 'build/vfx-gate-a.png', '8') 120 -SlotWaitSeconds 30)[0]) | ConvertFrom-Json -AsHashtable -DateKind String
    $previewB = (@(Invoke-BeProcess $exe @('preview', 'editor/vfx-assets/presets/vfx_world_combat_hitspark.prefab', 'build/vfx-gate-b.png', '8') 120 -SlotWaitSeconds 30)[0]) | ConvertFrom-Json -AsHashtable -DateKind String
    $previewC = (@(Invoke-BeProcess $exe @('preview', 'editor/vfx-assets/presets/vfx_world_combat_hitspark.prefab', 'build/vfx-gate-c.png', '18') 120 -SlotWaitSeconds 30)[0]) | ConvertFrom-Json -AsHashtable -DateKind String
    if ($previewA.hash -ne $previewB.hash -or $previewA.hash -eq $previewC.hash) { throw 'Preview determinism or animation failed' }

    # Runtime source modules must not reference the editor-only asset library.
    $runtimeHits = @(Get-ChildItem -LiteralPath (Join-Path $root 'src') -Recurse -Filter '*.wang' -File |
        Where-Object { $_.FullName -notmatch '/editor/' } |
        Select-String -Pattern 'editor/vfx-assets/' -SimpleMatch)
    if ($runtimeHits.Count -gt 0) { throw 'Runtime source references editor/vfx-assets/' }

    [ordered]@{ ok = $true; group = 'AI'; editorOnlyTextures = $pngs.Count; presets = $presets.Count;
        ownership = $sources.Count; vm = 5; native = $nativePassed;
        previewHash = $previewA.hash; runtimeBoundary = $true } | ConvertTo-Json -Compress
} finally {
    Pop-Location
}
