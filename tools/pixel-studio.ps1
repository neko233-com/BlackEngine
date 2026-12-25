#requires -Version 7.5
# Built-in editor-only 2D pixel painting authoring CLI.
# Built-in palettes, brushes and sample sprites never enter a runtime player assets/ folder.
param(
    [Parameter(Mandatory)][ValidateSet('list', 'bake', 'new', 'demo', 'validate', 'preview')][string]$Action,
    [string]$OutDir = '',
    [string]$Out = '',
    [ValidateRange(1, 256)][int]$Width = 16,
    [ValidateRange(1, 256)][int]$Height = 16,
    [string]$Palette = 'pico8_like',
    [string]$Variant = 'default',
    [string]$Catalog = '',
    [string]$WangExe = ''
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot
Push-Location $root
try {
    . ./scripts/guard.ps1
    $w = Get-Wang -WangExe $WangExe
    $built = Invoke-BeBuildBin -Wang $w -Entry (Join-Path $root 'src/tools/PixelStudioTool.wang') `
        -OutDir (Join-Path $root 'build/pixel-studio') -Root $root `
        -ExtraArgs @('--backend', 'native', '--no-plugins') -RequireOwnership `
        -SlotWaitSeconds 30 -TimeoutSeconds 300
    $exe = $built.Exe.FullName

    function Assert-EditorOnlyOutput([string]$Path, [string]$Label) {
        if (!$Path) { throw "Missing $Label" }
        $full = [IO.Path]::GetFullPath($Path, $PWD.Path)
        $parts = $full.Replace('\', '/').Split('/')
        foreach ($part in $parts) {
            if ($part -ieq 'assets') {
                throw "Refusing to write built-in editor-only pixel assets into a runtime project assets/ folder: $Path"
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

    function Invoke-PixelTool([string[]]$ToolArgs) {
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
        throw 'Pixel Studio tool produced no JSON output'
    }

    if ($Action -eq 'list') {
        Invoke-PixelTool @('catalog')
        return
    }

    if ($Action -eq 'bake') {
        if (!$OutDir) { $OutDir = 'editor/pixel-assets' }
        $dir = Assert-EditorOnlyOutput $OutDir 'output directory'
        Invoke-PixelTool @('bake', $dir)
        return
    }

    if ($Action -eq 'new') {
        if (!$Out) { throw 'Missing -Out' }
        $target = Assert-EditorOnlyOutput $Out 'PNG output'
        Invoke-PixelTool @('new', ([string]$Width), ([string]$Height), $target, $Palette)
        return
    }

    if ($Action -eq 'demo') {
        if (!$Out) { throw 'Missing -Out' }
        $target = Assert-EditorOnlyOutput $Out 'PNG output'
        Invoke-PixelTool @('demo', $target, $Variant)
        return
    }

    if ($Action -eq 'validate') {
        if (!$Catalog) { $Catalog = Join-Path $root 'editor/pixel-assets/catalog.json' }
        $full = [IO.Path]::GetFullPath($Catalog, $PWD.Path)
        if (![IO.File]::Exists($full)) { throw "Missing catalog: $Catalog" }
        Invoke-PixelTool @('validate', $full)
        return
    }

    if ($Action -eq 'preview') {
        if (!$Out) { throw 'Missing -Out' }
        $target = [IO.Path]::GetFullPath($Out, $PWD.Path)
        if (![IO.File]::Exists($target)) { throw "Missing preview file: $Out" }
        Invoke-PixelTool @('inspect', $target)
        return
    }
} finally {
    Pop-Location
}
