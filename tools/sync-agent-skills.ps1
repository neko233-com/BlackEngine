#requires -Version 7.7
# Maintainer sync: copy the core pack of the BlackEngine-agent-skills module into the
# engine built-in snapshot (skills/agent-skills) and vendor the Wang CLI core into
# tools/agent-skills-cli/src. Use -Check to verify without writing.
[CmdletBinding()]
param(
    [string]$ModuleRoot = '',
    [string]$EngineRoot = '',
    [switch]$Check,
    [switch]$Quiet
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$defaultEngine = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$engine = [IO.Path]::GetFullPath($(if ($EngineRoot) { $EngineRoot } else { $defaultEngine })).TrimEnd([IO.Path]::DirectorySeparatorChar)
if (!$ModuleRoot) { $ModuleRoot = Join-Path (Split-Path -Parent $engine) 'BlackEngine-agent-skills' }
$module = [IO.Path]::GetFullPath($ModuleRoot)
$snapshot = Join-Path $engine 'skills/agent-skills'
$cliDir = Join-Path $engine 'tools/agent-skills-cli/src'
$mismatches = [Collections.Generic.List[string]]::new()
$copied = 0

function Get-FileMap([string]$Root) {
    $map = [ordered]@{}
    if (![IO.Directory]::Exists($Root)) { return $map }
    foreach ($f in Get-ChildItem -LiteralPath $Root -File -Recurse -Force | Sort-Object { $_.FullName.Substring($Root.Length).Replace('\', '/') }) {
        $rel = $f.FullName.Substring($Root.Length).TrimStart('\', '/').Replace('\', '/')
        $map[$rel] = (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
    }
    return $map
}
function Compare-Tree([string]$Label, [string]$Src, [string]$Dst) {
    $a = Get-FileMap $Src
    $b = Get-FileMap $Dst
    foreach ($k in $a.Keys) {
        if (!$b.Contains($k)) { $mismatches.Add("$Label missing: $k") }
        elseif ($b[$k] -cne $a[$k]) { $mismatches.Add("$Label differs: $k") }
    }
    foreach ($k in $b.Keys) { if (!$a.Contains($k)) { $mismatches.Add("$Label extra: $k") } }
}
function Copy-TreeExact([string]$Src, [string]$Dst) {
    if (![IO.Directory]::Exists($Src)) { throw "Source directory missing: $Src" }
    if ([IO.Directory]::Exists($Dst)) { Remove-Item -LiteralPath $Dst -Recurse -Force }
    [void][IO.Directory]::CreateDirectory($Dst)
    foreach ($f in Get-ChildItem -LiteralPath $Src -File -Recurse -Force) {
        $rel = $f.FullName.Substring($Src.Length).TrimStart('\', '/')
        $target = Join-Path $Dst $rel
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($target))
        [IO.File]::Copy($f.FullName, $target, $false)
    }
}

if (![IO.File]::Exists((Join-Path $module 'module.json'))) { throw "Module root is not BlackEngine-agent-skills: $module" }
$mod = Get-Content -LiteralPath (Join-Path $module 'module.json') -Raw | ConvertFrom-Json -AsHashtable -DateKind String
$catalog = Get-Content -LiteralPath (Join-Path $module 'catalog.json') -Raw | ConvertFrom-Json -AsHashtable -DateKind String
$agents = Get-Content -LiteralPath (Join-Path $module 'agents.json') -Raw | ConvertFrom-Json -AsHashtable -DateKind String
$prov = Get-Content -LiteralPath (Join-Path $module 'provenance.json') -Raw | ConvertFrom-Json -AsHashtable -DateKind String
$corePack = @($mod.packs | Where-Object { $_.id -ceq 'core' })
if ($corePack.Count -ne 1) { throw 'Module module.json missing core pack' }
$truncatedMod = [ordered]@{}
foreach ($k in $mod.Keys) {
    if ($k -ceq 'packs') { continue }
    $truncatedMod[$k] = $mod[$k]
}
$truncatedMod['packs'] = $corePack
$truncatedMod['snapshot'] = $true
$coreSkills = @($catalog.skills | Where-Object { $_.pack -ceq 'core' })
$truncatedCatalog = [ordered]@{
    schema = $catalog.schema; module = $catalog.module; version = $catalog.version
    skillCount = $coreSkills.Count; packs = @($catalog.packs | Where-Object { $_.id -ceq 'core' }); skills = $coreSkills
}
$commit = 'local'
if (Test-Path -LiteralPath (Join-Path $module '.git')) {
    try {
        $line = @(& git -C $module rev-parse HEAD 2>$null) | Select-Object -First 1
        if ($line -and ([string]$line).Trim() -match '^[0-9a-f]{7,40}$') { $commit = ([string]$line).Trim() }
    } catch { }
}
$snapshotMeta = [ordered]@{
    schema = 'blackengine.agent-skills-snapshot/1'
    module = [string]$mod.name; id = [string]$mod.id; version = [string]$mod.version
    sourceRepo = [string]$mod.repo; commit = $commit; pack = 'core'; skillCount = $coreSkills.Count
}

if ($Check) {
    Compare-Tree 'snapshot/skills' (Join-Path $module 'skills') (Join-Path $snapshot 'skills')
    Compare-Tree 'snapshot/cli' (Join-Path $module 'src') $cliDir
    $mirrors = @()
    foreach ($pm in Get-ChildItem -LiteralPath (Join-Path $engine 'pm/skills') -Directory -ErrorAction SilentlyContinue) {
        $rel = "skills/$($pm.Name)/SKILL.md"
        $mirrors += @{ rel = $rel; file = (Join-Path $pm.FullName 'SKILL.md') }
    }
    foreach ($plat in Get-ChildItem -LiteralPath (Join-Path $engine 'platforms') -Directory -ErrorAction SilentlyContinue) {
        $skill = Join-Path $plat.FullName 'SKILL.md'
        if (![IO.File]::Exists($skill)) { continue }
        $name = (Select-String -LiteralPath $skill -Pattern '^name:\s*(.+)$' | Select-Object -First 1).Matches.Groups[1].Value.Trim()
        $mirrors += @{ rel = "skills/$name/SKILL.md"; file = $skill }
    }
    foreach ($m in $mirrors) {
        $src = Join-Path $module $m.rel
        if (![IO.File]::Exists($src)) { $mismatches.Add("mirror missing in module: $($m.rel)"); continue }
        if ((Get-FileHash -LiteralPath $src -Algorithm SHA256).Hash -cne (Get-FileHash -LiteralPath $m.file -Algorithm SHA256).Hash) {
            $mismatches.Add("engine mirror differs from module: $($m.rel)")
        }
    }
    $report = [ordered]@{ schema = 'blackengine.agent-skills-sync/1'; ok = ($mismatches.Count -eq 0); moduleRoot = $module; snapshot = $snapshot; mismatches = @($mismatches) }
    if (!$Quiet) { $report | ConvertTo-Json -Compress -Depth 6 }
    if ($mismatches.Count -gt 0) { exit 1 }
    exit 0
}

if ([IO.Directory]::Exists($snapshot)) { Remove-Item -LiteralPath $snapshot -Recurse -Force }
[void][IO.Directory]::CreateDirectory($snapshot)
Copy-TreeExact (Join-Path $module 'skills') (Join-Path $snapshot 'skills')
[IO.File]::Copy((Join-Path $module 'agents.json'), (Join-Path $snapshot 'agents.json'), $true)
[IO.File]::Copy((Join-Path $module 'provenance.json'), (Join-Path $snapshot 'provenance.json'), $true)
$utf8 = [Text.UTF8Encoding]::new($false)
[IO.File]::WriteAllText((Join-Path $snapshot 'module.json'), (($truncatedMod | ConvertTo-Json -Depth 12) + "`n"), $utf8)
[IO.File]::WriteAllText((Join-Path $snapshot 'catalog.json'), (($truncatedCatalog | ConvertTo-Json -Depth 12) + "`n"), $utf8)
[IO.File]::WriteAllText((Join-Path $snapshot 'snapshot.json'), (($snapshotMeta | ConvertTo-Json -Depth 6) + "`n"), $utf8)
Copy-TreeExact (Join-Path $module 'src') $cliDir
$copied = (Get-ChildItem -LiteralPath $snapshot -File -Recurse -Force | Measure-Object).Count + (Get-ChildItem -LiteralPath $cliDir -File -Force | Measure-Object).Count
$result = [ordered]@{
    schema = 'blackengine.agent-skills-sync/1'; ok = $true; action = 'sync'; moduleRoot = $module; snapshot = $snapshot
    cliDir = $cliDir; commit = $commit; version = [string]$mod.version; skills = $coreSkills.Count; files = $copied
}
if (!$Quiet) { $result | ConvertTo-Json -Compress -Depth 6 }
