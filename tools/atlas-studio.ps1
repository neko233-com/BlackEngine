#requires -Version 7.5
# Built-in editor-only 2D sprite atlas / tileset authoring wrapper (AI group).
# Built-in samples live under editor/atlas-assets and are NEVER written into a
# runtime project assets/ folder or packaged into player builds.
param(
    [ValidateSet('list', 'bake', 'pack', 'validate', 'preview', 'optimize', 'compose-anim', 'slice-anim', 'export-meta')]
    [string]$Action = 'list',
    [string]$InputFile = '',
    [string]$Out = '',
    [string]$File = '',
    [string]$AtlasPng = '',
    [int]$Width = 512,
    [int]$Height = 512,
    [int]$Padding = 2,
    [string]$Algorithm = 'maxrects-bssf',
    [string]$Sort = 'height',
    [switch]$NoRotate,
    [switch]$Pot,
    [switch]$Square,
    [int]$Extrude = 0,
    [switch]$NoTrim,
    [switch]$NoDedup,
    [switch]$Multi,
    [int]$Fps = 12,
    [int]$Columns = 2,
    [int]$Scale = 2,
    [ValidateSet('hash', 'array')][string]$MetaFormat = 'hash',
    [string]$WangExe = ''
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot

function Resolve-SafeRel([string]$Value) {
    if (!$Value -or [IO.Path]::IsPathRooted($Value) -or $Value.Contains('\') -or $Value.Contains('..')) {
        throw "Unsafe relative path: $Value"
    }
    $parts = $Value.Replace('\', '/').Split('/')
    foreach ($part in $parts) {
        if ($part.ToLowerInvariant() -eq 'assets') {
            throw "Editor-only Atlas Studio refuses runtime assets/ path: $Value"
        }
    }
    return $Value.Replace('\', '/')
}

function Convert-BoolFlag([bool]$Flag) {
    if ($Flag) { return '1' }
    return '0'
}

Push-Location $root
try {
    if ($Action -eq 'list') {
        $catalog = Join-Path $root 'editor/atlas-assets/catalog.json'
        if (![IO.File]::Exists($catalog)) { throw 'Built-in Atlas Studio catalog missing; run -Action bake' }
        $doc = Get-Content -LiteralPath $catalog -Raw | ConvertFrom-Json -AsHashtable -DateKind String
        [ordered]@{ ok = $true; group = 'AI'; editorOnly = $true; format = $doc.format;
            count = $doc.count; frames = $doc.frameCount; palettes = @($doc.palettes).Count;
            categories = @($doc.categories).Count } | ConvertTo-Json -Compress
        return
    }

    . ./scripts/guard.ps1
    $w = Get-Wang -WangExe $WangExe
    $built = Invoke-BeBuildBin -Wang $w -Entry (Join-Path $root 'src/tools/AtlasStudioTool.wang') `
        -OutDir (Join-Path $root 'build/atlas-studio') -Root $root `
        -ExtraArgs @('--backend', 'native', '--no-plugins') -RequireOwnership `
        -SlotWaitSeconds 30 -TimeoutSeconds 300
    $exe = $built.Exe.FullName

    function Invoke-AtlasCli([string[]]$CliArgs) {
        $line = (@(Invoke-BeProcess $exe $CliArgs 240 -SlotWaitSeconds 30) -join "`n").Trim()
        $json = $line | ConvertFrom-Json -AsHashtable -DateKind String
        if (!$json.ok) { throw "Atlas Studio CLI failed: $line" }
        return $json
    }

    if ($Action -eq 'bake') {
        $out = if ($Out) { Resolve-SafeRel $Out } else { 'editor/atlas-assets' }
        if (!$out.StartsWith('editor/')) {
            throw "Built-in Atlas Studio assets must stay under editor/: $out"
        }
        Invoke-AtlasCli @('bake', $out) | ConvertTo-Json -Compress
        return
    }

    if ($Action -eq 'pack') {
        if (!$InputFile -or !$Out) { throw 'Missing -InputFile or -Out' }
        Invoke-AtlasCli @('pack', (Resolve-SafeRel $InputFile), (Resolve-SafeRel $Out),
            ([string]$Width), ([string]$Padding)) | ConvertTo-Json -Compress
        return
    }

    if ($Action -eq 'validate') {
        if (!$File) { throw 'Missing -File' }
        Invoke-AtlasCli @('validate', (Resolve-SafeRel $File)) | ConvertTo-Json -Compress
        return
    }

    if ($Action -eq 'preview') {
        if (!$File -or !$AtlasPng -or !$Out) { throw 'Missing -File, -AtlasPng or -Out' }
        Invoke-AtlasCli @('preview', (Resolve-SafeRel $File), (Resolve-SafeRel $AtlasPng),
            (Resolve-SafeRel $Out), ([string]$Scale)) | ConvertTo-Json -Compress
        return
    }

    if ($Action -eq 'optimize') {
        if (!$InputFile -or !$Out) { throw 'Missing -InputFile or -Out' }
        Invoke-AtlasCli @('optimize', (Resolve-SafeRel $InputFile), (Resolve-SafeRel $Out),
            ([string]$Width), ([string]$Height), $Algorithm, $Sort,
            (Convert-BoolFlag (-not $NoRotate)), (Convert-BoolFlag $Pot),
            (Convert-BoolFlag $Square), ([string]$Extrude),
            (Convert-BoolFlag (-not $NoTrim)), (Convert-BoolFlag (-not $NoDedup)),
            (Convert-BoolFlag $Multi)) | ConvertTo-Json -Compress
        return
    }

    if ($Action -eq 'compose-anim') {
        if (!$InputFile -or !$Out) { throw 'Missing -InputFile or -Out' }
        Invoke-AtlasCli @('compose-anim', (Resolve-SafeRel $InputFile), (Resolve-SafeRel $Out),
            ([string]$Fps), ([string]$Columns), ([string]$Padding)) | ConvertTo-Json -Compress
        return
    }

    if ($Action -eq 'slice-anim') {
        if (!$File -or !$AtlasPng -or !$Out) { throw 'Missing -File, -AtlasPng or -Out' }
        Invoke-AtlasCli @('slice-anim', (Resolve-SafeRel $File), (Resolve-SafeRel $AtlasPng),
            (Resolve-SafeRel $Out)) | ConvertTo-Json -Compress
        return
    }

    if ($Action -eq 'export-meta') {
        if (!$File -or !$Out) { throw 'Missing -File or -Out' }
        Invoke-AtlasCli @('export-meta', (Resolve-SafeRel $File),
            (Resolve-SafeRel $Out), $MetaFormat) | ConvertTo-Json -Compress
        return
    }
} finally {
    Pop-Location
}
