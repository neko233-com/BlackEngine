#requires -Version 7.5
# Built-in editor-only audio authoring wrapper. Built-in SFX never enter a runtime player assets/ folder.
param(
    [ValidateSet('list', 'bake', 'synth', 'validate', 'peaks')][string]$Action = 'list',
    [string]$OutDir = '',
    [string]$Out = '',
    [string]$Kind = '',
    [ValidateRange(10, 10000)][long]$DurationMs = 200,
    [ValidateRange(0, 9223372036854775807)][long]$Seed = 1001,
    [long]$Buckets = 64,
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
    $built = Invoke-BeBuildBin -Wang $w -Entry (Join-Path $root 'src/tools/AudioStudioTool.wang') `
        -OutDir (Join-Path $root 'build/audio-studio') -Root $root `
        -ExtraArgs @('--backend', 'native', '--no-plugins') -RequireOwnership `
        -SlotWaitSeconds 30 -TimeoutSeconds 300
    $exe = $built.Exe.FullName

    function Assert-EditorOnlyOutput([string]$Path, [string]$Label) {
        if (!$Path) { throw "Missing $Label" }
        $full = [IO.Path]::GetFullPath($Path, $PWD.Path)
        $parts = $full.Replace('\', '/').Split('/')
        foreach ($part in $parts) {
            if ($part -eq 'assets') {
                throw "Refusing to write built-in editor-only SFX into a runtime project assets/ folder: $Path"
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

    if ($Action -eq 'list') {
        $lines = @(Invoke-BeProcess $exe @('catalog') 120 -SlotWaitSeconds 30)
        $lines | ForEach-Object { $_ }
        return
    }

    if ($Action -eq 'bake') {
        if (!$OutDir) { $OutDir = 'editor/audio-assets' }
        $dir = Assert-EditorOnlyOutput $OutDir 'output directory'
        $lines = @(Invoke-BeProcess $exe @('bake', $dir) 180 -SlotWaitSeconds 30)
        $lines | ForEach-Object { $_ }
        return
    }

    if ($Action -eq 'synth') {
        if (!$Kind) { throw 'Missing -Kind' }
        if (!$Out) { throw 'Missing -Out' }
        $target = Assert-EditorOnlyOutput $Out 'WAV output'
        $lines = @(Invoke-BeProcess $exe @('synth', $Kind, ([string]$DurationMs), ([string]$Seed), $target) 120 -SlotWaitSeconds 30)
        $lines | ForEach-Object { $_ }
        return
    }

    if ($Action -eq 'validate') {
        if (!$Catalog) { $Catalog = Join-Path $root 'editor/audio-assets/catalog.json' }
        if (![IO.File]::Exists($Catalog)) { throw "Missing catalog: $Catalog" }
        $lines = @(Invoke-BeProcess $exe @('validate', ([IO.Path]::GetFullPath($Catalog))) 180 -SlotWaitSeconds 30)
        $lines | ForEach-Object { $_ }
        return
    }

    if ($Action -eq 'peaks') {
        if (!$Kind) { throw 'Missing -Kind' }
        if ($Buckets -lt 1 -or $Buckets -gt 4096) { throw '-Buckets must be in 1..4096' }
        $lines = @(Invoke-BeProcess $exe @('peaks', $Kind, ([string]$DurationMs), ([string]$Seed), ([string]$Buckets)) 120 -SlotWaitSeconds 30)
        $lines | ForEach-Object { $_ }
        return
    }
} finally {
    Pop-Location
}
