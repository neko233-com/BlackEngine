#requires -Version 7.5
# Built-in editor-only 3D non-model heightfield/terrain authoring CLI.
# Built-in sample heightmaps and splat maps never enter a runtime player assets/ folder.
param(
    [Parameter(Mandatory)][ValidateSet('list', 'bake', 'new', 'validate', 'preview')][string]$Action,
    [string]$OutDir = '',
    [string]$Out = '',
    [string]$Json = '',
    [string]$Catalog = '',
    [ValidateSet('flat', 'hills', 'ridges', 'island', 'crater', 'canyon', 'dunes')][string]$Profile = 'hills',
    [ValidateRange(1, 256)][int]$Width = 64,
    [ValidateRange(1, 256)][int]$Height = 64,
    [long]$Seed = 1011,
    [string]$WangExe = ''
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot
Push-Location $root
try {
    . ./scripts/guard.ps1
    $w = Get-Wang -WangExe $WangExe
    $built = Invoke-BeBuildBin -Wang $w -Entry (Join-Path $root 'src/tools/TerrainStudioTool.wang') `
        -OutDir (Join-Path $root 'build/terrain-studio') -Root $root `
        -ExtraArgs @('--backend', 'native', '--no-plugins') -RequireOwnership `
        -SlotWaitSeconds 30 -TimeoutSeconds 300
    $exe = $built.Exe.FullName

    function Assert-EditorOnlyOutput([string]$Path, [string]$Label) {
        if (!$Path) { throw "Missing $Label" }
        $full = [IO.Path]::GetFullPath($Path, $PWD.Path)
        $parts = $full.Replace('\', '/').Split('/')
        foreach ($part in $parts) {
            if ($part -ieq 'assets') {
                throw "Refusing to write built-in editor-only terrain assets into a runtime project assets/ folder: $Path"
            }
        }
        $cursor = Get-Item -LiteralPath $full -Force -ErrorAction SilentlyContinue
        while ($cursor) {
            if ($cursor.Attributes -band [IO.FileAttributes]::ReparsePoint) {
                throw "Refusing linked $Label path: $Path"
            }
            $cursor = $cursor.Parent
        }
        return $full
    }

    function Invoke-TerrainTool([string[]]$ToolArgs) {
        $lines = @(Invoke-BeProcess $exe $ToolArgs 180 -SlotWaitSeconds 30)
        foreach ($line in $lines) {
            if ($line -and $line.Trim()) {
                $parsed = $line | ConvertFrom-Json
                if ($null -ne $parsed.ok -and !$parsed.ok) {
                    Write-Output $line
                    exit 1
                }
                Write-Output $line
                return
            }
        }
        throw 'Terrain Studio tool produced no JSON output'
    }

    if ($Action -eq 'list') {
        Invoke-TerrainTool @('catalog')
        return
    }

    if ($Action -eq 'bake') {
        if (!$OutDir) { $OutDir = 'editor/terrain-assets' }
        $dir = Assert-EditorOnlyOutput $OutDir 'output directory'
        Invoke-TerrainTool @('bake', $dir)
        return
    }

    if ($Action -eq 'new') {
        if (!$OutDir) { $OutDir = 'build/terrain-studio-new' }
        $dir = Assert-EditorOnlyOutput $OutDir 'output directory'
        Invoke-TerrainTool @('new', $Profile, ([string]$Width), ([string]$Height), ([string]$Seed), $dir)
        return
    }

    if ($Action -eq 'validate') {
        $target = if ($Json) { $Json } else { $Catalog }
        if (!$target) { $target = Join-Path $root 'editor/terrain-assets/catalog.json' }
        $full = [IO.Path]::GetFullPath($target, $PWD.Path)
        if (![IO.File]::Exists($full)) { throw "Missing terrain JSON: $target" }
        Invoke-TerrainTool @('validate', $full)
        return
    }

    if ($Action -eq 'preview') {
        if (!$Json) { throw 'Missing -Json terrain JSON' }
        if (!$Out) { throw 'Missing -Out' }
        $source = [IO.Path]::GetFullPath($Json, $PWD.Path)
        if (![IO.File]::Exists($source)) { throw "Missing terrain JSON: $Json" }
        $target = Assert-EditorOnlyOutput $Out 'preview PNG output'
        Invoke-TerrainTool @('preview', $source, $target)
        return
    }
} finally {
    Pop-Location
}
