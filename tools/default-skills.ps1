#requires -Version 7.7
# Bundled default skills registry and materializer.
# Default materialization auto-pulls vbuilder into the sibling repo (unless -Offline is explicit).
[CmdletBinding()]
param(
    [ValidateSet('List','Materialize','Ensure')][string]$Action = 'List',
    [string]$Project = '',
    [string]$EngineRoot = '',
    [string]$RepoDir = '',
    [string]$RepoUrl = 'https://github.com/neko233-com/vbuilder.git',
    [string]$Branch = 'main',
    [switch]$Offline,
    [switch]$NoPull,
    [switch]$NoBuild,
    [switch]$SkipProjectCopy
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$engine = [IO.Path]::GetFullPath($(if ($EngineRoot) { $EngineRoot } else { Join-Path $PSScriptRoot '..' }))
$bundled = @('vbuilder')

function Assert-SkillSource([string]$Name) {
    $path = Join-Path $engine "skills/$Name/SKILL.md"
    $item = Get-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue
    if (!$item -or $item.PSIsContainer -or $item.LinkType -or $item.Length -gt 65536) {
        throw "Bundled default skill missing or invalid: $path"
    }
    $text = [IO.File]::ReadAllText($path)
    if (!$text.StartsWith("---`n", [StringComparison]::Ordinal) -and !$text.StartsWith("---`r`n", [StringComparison]::Ordinal)) {
        throw "Default skill lacks frontmatter: $path"
    }
    return $path
}
foreach ($name in $bundled) { $null = Assert-SkillSource $name }

if ($Action -eq 'List') {
    $skills = @(foreach ($name in $bundled) {
        $src = Join-Path $engine "skills/$name/SKILL.md"
        [ordered]@{ id = $name; path = $src; sha256 = (Get-FileHash -LiteralPath $src -Algorithm SHA256).Hash.ToLowerInvariant() }
    })
    [ordered]@{ schema = 'blackengine.default-skills/1'; ok = $true; engineRoot = $engine; skills = $skills } | ConvertTo-Json -Compress -Depth 6
    exit 0
}

function Invoke-Ensure([bool]$OfflineValue) {
    $opts = @{
        Action = 'Ensure'; EngineRoot = $engine; RepoUrl = $RepoUrl; Branch = $Branch
        Offline = $OfflineValue; NoPull = [bool]$NoPull; NoBuild = [bool]$NoBuild
    }
    if ($RepoDir) { $opts.RepoDir = $RepoDir }
    $json = @(& "$PSScriptRoot/ensure-vbuilder.ps1" @opts)
    return ($json[-1] | ConvertFrom-Json -DateKind String)
}

if ($Action -eq 'Ensure') {
    Invoke-Ensure $Offline | ConvertTo-Json -Compress -Depth 8
    exit 0
}

$projectPath = if ($Project) { [IO.Path]::GetFullPath($Project) } else { $engine }
$projItem = Get-Item -LiteralPath $projectPath -Force -ErrorAction SilentlyContinue
if (!$projItem -or !$projItem.PSIsContainer -or $projItem.LinkType) {
    throw "Invalid project directory for default skill materialization: $projectPath"
}

# Auto-pull first so a failed fetch does not leave a half-materialized skill claiming vbuilder is ready.
$ensureResult = $null
if (!$Offline) {
    $ensureResult = Invoke-Ensure $false
}

$files = @()
if (!$SkipProjectCopy) {
    foreach ($name in $bundled) {
        $src = Assert-SkillSource $name
        $destDir = Join-Path $projectPath ".opencode/skills/$name"
        [void][IO.Directory]::CreateDirectory($destDir)
        $dest = Join-Path $destDir 'SKILL.md'
        if (Test-Path -LiteralPath $dest) {
            $existing = Get-Item -LiteralPath $dest -Force
            if ($existing.LinkType) { throw "Refusing linked skill target: $dest" }
            $tmp = Join-Path $destDir ('.SKILL-' + [Guid]::NewGuid().ToString('N') + '.tmp')
            try {
                [IO.File]::Copy($src, $tmp, $false)
                [IO.File]::Move($tmp, $dest, $true)
            } finally {
                if ([IO.File]::Exists($tmp)) { [IO.File]::Delete($tmp) }
            }
        } else {
            [IO.File]::Copy($src, $dest, $false)
        }
        $files += $dest
    }
}

[ordered]@{
    schema = 'blackengine.default-skills-materialize/1'
    ok = $true
    project = $projectPath
    offline = [bool]$Offline
    files = $files
    ensure = $ensureResult
} | ConvertTo-Json -Compress -Depth 8
