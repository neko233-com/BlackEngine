#requires -Version 7.5
# Built-in editor-only VFX authoring wrapper (AI group).
# Naming: vfx_world_{module}_{unique}.prefab / vfx_ui_{module}_{unique}.prefab
# Built-in textures live in editor/vfx-assets and never enter runtime player builds.
param(
    [ValidateSet('list', 'bake', 'new', 'validate', 'preview', 'export')][string]$Action = 'list',
    [ValidateSet('world', 'ui')][string]$Space = 'world',
    [string]$Module = '',
    [string]$Unique = '',
    [string]$Preset = '',
    [string]$Category = '',
    [string]$Query = '',
    [string]$Project = '',
    [switch]$Draft,
    [switch]$Force,
    [string]$File = '',
    [string]$Out = '',
    [long]$Tick = 12,
    [string]$RelOut = '',
    [string]$WangExe = ''
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot
$rx = '\A[a-z][a-z0-9_]{0,31}\z'
$ux = '\A[a-z0-9][a-z0-9]{0,31}\z'
$nameRx = '\Avfx_(?:world|ui)_[a-z][a-z0-9_]{0,31}_[a-z0-9][a-z0-9]{0,31}\.prefab\z'

function Test-VfxName([string]$SpaceValue, [string]$ModuleValue, [string]$UniqueValue) {
    if ($ModuleValue -cnotmatch $rx -or $ModuleValue.Contains('__')) { throw "Invalid -Module: $ModuleValue" }
    if ($UniqueValue -cnotmatch $ux) { throw "Invalid -Unique: $UniqueValue" }
    return "vfx_$($SpaceValue)_$($ModuleValue)_$($UniqueValue).prefab"
}

function Resolve-SafeRel([string]$Value) {
    if (!$Value -or $Value.StartsWith('/') -or $Value.StartsWith('\') -or
        $Value.Contains('..') -or $Value.Contains('\') -or
        $Value.Contains('editor/vfx-assets/')) {
        throw "Unsafe relative path: $Value"
    }
    return $Value
}

Push-Location $root
try {
    if ($Action -eq 'list') {
        $catalog = Join-Path $root 'editor/vfx-assets/catalog.json'
        if (![IO.File]::Exists($catalog)) { throw 'Built-in VFX texture catalog missing; run -Action bake' }
        $doc = Get-Content -LiteralPath $catalog -Raw | ConvertFrom-Json -AsHashtable -DateKind String
        $items = @($doc.textures)
        if ($Category) { $items = @($items | Where-Object { $_.family -ceq $Category }) }
        if ($Query) { $items = @($items | Where-Object { $_.id.Contains($Query) -or $_.tags.Contains($Query) }) }
        [ordered]@{ ok = $true; group = 'AI'; editorOnly = $true; count = $items.Count; textures = $items } |
            ConvertTo-Json -Depth 8 -Compress
        return
    }

    . ./scripts/guard.ps1
    $w = Get-Wang -WangExe $WangExe
    $built = Invoke-BeBuildBin -Wang $w -Entry (Join-Path $root 'src/tools/VfxStudioTool.wang') `
        -OutDir (Join-Path $root 'build/vfx-studio') -Root $root `
        -ExtraArgs @('--backend', 'native', '--no-plugins') -RequireOwnership `
        -SlotWaitSeconds 30 -TimeoutSeconds 300
    $exe = $built.Exe.FullName

    if ($Action -eq 'bake') {
        $out = if ($Out) { Resolve-SafeRel $Out } else { 'editor/vfx-assets' }
        if (!$out.StartsWith('editor/')) { throw 'Built-in VFX assets must stay under editor/' }
        @(Invoke-BeProcess $exe @('bake', $out) 240 -SlotWaitSeconds 30) | ForEach-Object { $_ }
        return
    }

    if ($Action -eq 'new') {
        $file = Test-VfxName $Space $Module $Unique
        $args = @('new', $Space, $Module, $Unique)
        if ($Preset) { $args += $Preset }
        $json = (@(Invoke-BeProcess $exe $args 120 -SlotWaitSeconds 30) -join "`n").Trim()
        $null = $json | ConvertFrom-Json -AsHashtable -DateKind String
        if ($Project -or $Draft) {
            if ($Project -and $Draft) { throw '-Project and -Draft are mutually exclusive' }
            if ($Draft) {
                $rel = "editor/vfx-workspace/$Space/$Module/$file"
                if ([IO.File]::Exists((Join-Path $root $rel)) -and !$Force) { throw "Exists (use -Force): $rel" }
                $target = Join-Path $root $rel
                [void][IO.Directory]::CreateDirectory((Split-Path -Parent $target))
                [IO.File]::WriteAllText($target, $json, [Text.UTF8Encoding]::new($false))
                [ordered]@{ ok = $true; group = 'AI'; editorOnly = $true; name = $file; path = $rel;
                    runtimeBoundary = $false } | ConvertTo-Json -Compress
                return
            }
            $projectRel = Resolve-SafeRel $Project
            $targetRel = "$projectRel/assets/vfx/$Space/$Module/$file"
            if ([IO.File]::Exists((Join-Path $root $targetRel)) -and !$Force) { throw "Exists (use -Force): $targetRel" }
            $stage = "build/vfx-studio-stage/$file"
            [void][IO.Directory]::CreateDirectory((Join-Path $root 'build/vfx-studio-stage'))
            [IO.File]::WriteAllText((Join-Path $root $stage), $json, [Text.UTF8Encoding]::new($false))
            @(Invoke-BeProcess $exe @('export', $stage, $projectRel, "assets/vfx/$Space/$Module/$file") 180 -SlotWaitSeconds 30) |
                ForEach-Object { $_ }
            return
        }
        $json
        return
    }

    if ($Action -eq 'validate') {
        if (!$File) { throw 'Missing -File' }
        $p = Resolve-SafeRel $File
        $leaf = [IO.Path]::GetFileName($p)
        if ($leaf -cnotmatch $nameRx) { throw "Invalid VFX prefab name: $leaf" }
        @(Invoke-BeProcess $exe @('validate', $p) 120 -SlotWaitSeconds 30) | ForEach-Object { $_ }
        return
    }

    if ($Action -eq 'preview') {
        if (!$File -or !$Out) { throw 'Missing -File or -Out' }
        @(Invoke-BeProcess $exe @('preview', (Resolve-SafeRel $File), (Resolve-SafeRel $Out), ([string]$Tick)) 180 -SlotWaitSeconds 30) |
            ForEach-Object { $_ }
        return
    }

    if ($Action -eq 'export') {
        if (!$File -or !$Project) { throw 'Missing -File or -Project' }
        $rel = if ($RelOut) { Resolve-SafeRel $RelOut } else {
            $leaf = [IO.Path]::GetFileName($File)
            if ($leaf -cnotmatch $nameRx) { throw "Invalid VFX prefab name: $leaf" }
            $sp = if ($leaf.StartsWith('vfx_ui_')) { 'ui' } else { 'world' }
            $rest = $leaf.Substring($sp -ceq 'ui' ? 7 : 10).Replace('.prefab', '')
            $cut = $rest.LastIndexOf('_')
            if ($cut -lt 1) { throw "Invalid VFX prefab name: $leaf" }
            "assets/vfx/$sp/$($rest.Substring(0, $cut))/$leaf"
        }
        @(Invoke-BeProcess $exe @('export', (Resolve-SafeRel $File), (Resolve-SafeRel $Project), $rel) 180 -SlotWaitSeconds 30) |
            ForEach-Object { $_ }
        return
    }
} finally {
    Pop-Location
}
