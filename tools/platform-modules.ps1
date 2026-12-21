#requires -Version 7.5
# Activate built-in platform modules and their bundled/overridden skills.
# Runtime contract is always hybrid AOT + wanglib interpretation.
param(
    [ValidateSet('Resolve','Activate','Deactivate')][string]$Action='Resolve',
    [Parameter(Mandatory)][string]$Project,
    [string]$Platform='',
    [string]$OutDir='',
    [switch]$Materialize
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=Split-Path $PSScriptRoot -Parent
$projectRoot=(Get-Item -LiteralPath $Project).FullName
$manifestPath="$projectRoot/blackengine.project.json"
if (![IO.File]::Exists($manifestPath)) { throw "Missing blackengine.project.json: $Project" }
$manifest=Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json -AsHashtable -DateKind String
$modules=@()
foreach ($file in Get-ChildItem -LiteralPath "$root/platforms" -Directory) {
    $meta="$($file.FullName)/module.json"
    if (![IO.File]::Exists($meta)) { continue }
    $m=Get-Content -LiteralPath $meta -Raw | ConvertFrom-Json -AsHashtable -DateKind String
    $m['dir']=$file.FullName
    $modules += $m
}
function Resolve-Module([string]$Name) {
    if (!$Name) { return $null }
    $key=$Name.Trim().ToLowerInvariant()
    foreach ($m in $modules) {
        $ids=@([string]$m.id,[string]$m.platform)+@($m.aliases | ForEach-Object { [string]$_ })
        foreach ($id in $ids) { if ($id.ToLowerInvariant() -eq $key) { return $m } }
    }
    return $null
}
function Test-ManifestModuleEnabled($module) {
    if (!$manifest.ContainsKey('platformModules') -or $null -eq $manifest.platformModules) { return $true }
    $cfg=$manifest.platformModules
    $keys=@([string]$module.id,[string]$module.platform)+@($module.aliases | ForEach-Object { [string]$_ })
    if ($cfg -is [System.Collections.IDictionary]) {
        foreach ($k in $cfg.Keys) {
            foreach ($id in $keys) {
                if ($id.ToLowerInvariant() -eq ([string]$k).ToLowerInvariant()) { return [bool]$cfg[$k] }
            }
        }
        return $true
    }
    if ($cfg -is [System.Collections.IEnumerable] -and $cfg -isnot [string]) {
        foreach ($item in $cfg) {
            foreach ($id in $keys) {
                if ($id.ToLowerInvariant() -eq ([string]$item).ToLowerInvariant()) { return $true }
            }
        }
        foreach ($item in $cfg) { if ([string]$item -match '^(true|false)$') { return [bool]::Parse([string]$item) } }
        return $false
    }
    return [bool]$cfg
}
function Resolve-SafeProjectPath([string]$Relative,[string]$What) {
    if ([IO.Path]::IsPathRooted($Relative)) { throw "$What must be project-relative: $Relative" }
    $full=[IO.Path]::GetFullPath((Join-Path $projectRoot $Relative))
    $prefix=$projectRoot.TrimEnd([IO.Path]::DirectorySeparatorChar)+[IO.Path]::DirectorySeparatorChar
    if (!$full.StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase)) { throw "$What escapes project: $Relative" }
    if (!$full.EndsWith('.md')) { return $null }
    if (![IO.File]::Exists($full)) { return $null }
    $item=Get-Item -LiteralPath $full
    if ($item.LinkType) { throw "$What cannot be a link: $Relative" }
    return $item.FullName
}
function Resolve-Skill($module) {
    $id=[string]$module.id
    if ($manifest.ContainsKey('platformSkillOverrides') -and $manifest.platformSkillOverrides) {
        $ov=$manifest.platformSkillOverrides
        if ($ov -is [System.Collections.IDictionary]) {
            $keys=@($id,[string]$module.platform)+@($module.aliases | ForEach-Object { [string]$_ })
            foreach ($k in $ov.Keys) {
                foreach ($name in $keys) {
                    if ($name.ToLowerInvariant() -eq ([string]$k).ToLowerInvariant()) {
                        $resolved=Resolve-SafeProjectPath ([string]$ov[$k]) "platformSkillOverrides.$k"
                        if (!$resolved) { throw "Skill override missing: $($ov[$k])" }
                        return @{ Path=$resolved; Override=$true; Source='manifest' }
                    }
                }
            }
        }
    }
    $local=Resolve-SafeProjectPath "platform-skills/$id/SKILL.md" "platform-skills/$id"
    if ($local) { return @{ Path=$local; Override=$true; Source='project' } }
    $builtin=Join-Path ([string]$module.dir) ([string]$module.skill)
    if (![IO.File]::Exists($builtin)) { throw "Built-in platform skill missing: $builtin" }
    return @{ Path=(Get-Item -LiteralPath $builtin).FullName; Override=$false; Source='builtin' }
}
function Invoke-Hook([string]$event,[string]$skill,[string]$moduleId) {
    $hook="$projectRoot/platform-hooks/$moduleId.ps1"
    if (![IO.File]::Exists($hook)) { return }
    $item=Get-Item -LiteralPath $hook
    if ($item.LinkType) { throw "Linked platform hook: $hook" }
    & $item.FullName -Event $event -Module $moduleId -Platform $Platform -Skill $skill
    if ((Test-Path variable:LASTEXITCODE) -and $LASTEXITCODE -ne 0) { throw "Platform hook failed at $event ($moduleId)" }
}
$module=Resolve-Module $Platform
if (!$module) {
    if ($Platform) { throw "No built-in platform module for: $Platform" }
    $summary=[ordered]@{ format='blackengine.platform-modules/1'; runtime='hybrid-aot+wanglib'; active=@(); modules=@() }
    if ($Action -eq 'Resolve') { $summary | ConvertTo-Json -Depth 8; exit 0 }
    throw 'Platform is required'
}
$id=[string]$module.id
$enabled=Test-ManifestModuleEnabled $module
$result=[ordered]@{
    format='blackengine.platform-modules/1'
    runtime='hybrid-aot+wanglib'
    platform=$Platform
    module=$id
    enabled=$enabled
    activated=$false
    reason=''
    skill=$null
    lifecycle=@()
    generatedAt=(Get-Date).ToUniversalTime().ToString('o')
}
if (!$enabled) {
    $result.reason='disabled'
} elseif ($Action -eq 'Resolve') {
    $s=Resolve-Skill $module
    $result.activated=$true
    $result.skill=$s
    $result.lifecycle=@('register','load','activate','ready')
} elseif ($Action -eq 'Deactivate') {
    Invoke-Hook 'deactivate' '' $id
    $result.activated=$false
    $result.reason='deactivated'
    $result.lifecycle=@('deactivate')
} else {
    $s=Resolve-Skill $module
    $events=@()
    foreach ($phase in 'register','load','activate','ready') {
        Invoke-Hook $phase ([string]$s.Path) $id
        if ($phase -eq 'load') { $events += "resolveSkill:$id" }
        $events += "${phase}:$id"
    }
    $result.activated=$true
    $result.skill=[ordered]@{ id=$id; path=[string]$s.Path; source=[string]$s.Source; override=[bool]$s.Override }
    $result.lifecycle=$events
    if ($OutDir) {
        $out=[IO.Directory]::CreateDirectory(($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutDir))).FullName
        [IO.Directory]::CreateDirectory("$out/platform-skills/$id") | Out-Null
        [IO.File]::Copy([string]$s.Path,"$out/platform-skills/$id/SKILL.md",$true)
        $result | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath "$out/platform-modules.json" -Encoding utf8NoBOM
    }
    if ($Materialize) {
        $skills="$projectRoot/.opencode/skills"
        [IO.Directory]::CreateDirectory("$skills/$id") | Out-Null
        [IO.File]::Copy([string]$s.Path,"$skills/$id/SKILL.md",$true)
        $result | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath "$skills/platform-modules.json" -Encoding utf8NoBOM
    }
}
$result | ConvertTo-Json -Depth 8