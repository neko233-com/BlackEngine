#requires -Version 7.7
# BlackEngine default skills: built-in BlackEngine-agent-skills module integration.
# - List: module catalog summary (source = module checkout or built-in snapshot)
# - Ensure: sync the module checkout (sibling ../BlackEngine-agent-skills; clean main ff-only)
# - Import / Materialize: import skills into a project for agent hosts (universal/opencode default)
# - Update / Check / Verify: re-import from module, report updates, verify installed skills
# Output is one line of JSON. Legacy vbuilder auto-ensure is preserved when vbuilder is selected.
[CmdletBinding()]
param(
    [ValidateSet('List', 'Ensure', 'Materialize', 'Import', 'Update', 'Check', 'Verify')][string]$Action = 'List',
    [string]$Project = '',
    [string]$EngineRoot = '',
    [string]$RepoDir = '',
    [string]$RepoUrl = 'https://github.com/neko233-com/vbuilder.git',
    [string]$Branch = 'main',
    [string]$Agents = '',
    [string]$Packs = '',
    [string]$Skills = '',
    [string]$Dirs = '',
    [switch]$DryRun,
    [switch]$Force,
    [switch]$Offline,
    [switch]$NoPull,
    [switch]$NoBuild,
    [switch]$SkipProjectCopy,
    [switch]$SkipVBuilderEnsure,
    [switch]$SkipModuleEnsure,
    [string]$ModuleDir = '',
    [string]$ModuleUrl = '',
    [string]$ModuleBranch = '',
    [switch]$Builtin
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$scriptRepo = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$engine = [IO.Path]::GetFullPath($(if ($EngineRoot) { $EngineRoot } else { $scriptRepo })).TrimEnd([IO.Path]::DirectorySeparatorChar)
$registryPath = Join-Path $engine 'tools/agent-skills.json'
if (![IO.File]::Exists($registryPath)) { $registryPath = Join-Path $scriptRepo 'tools/agent-skills.json' }
if (![IO.File]::Exists($registryPath)) { throw 'agent-skills registry missing: tools/agent-skills.json' }
$registry = Get-Content -LiteralPath $registryPath -Raw | ConvertFrom-Json -AsHashtable -DateKind String
if ([string]$registry.format -cne 'be.agent-skills-module/1') { throw 'Invalid agent-skills registry format' }
if ($registry.enabled -eq $false -and !$Force) {
    [ordered]@{ schema = 'blackengine.default-skills/1'; ok = $false; error = 'agent-skills module disabled by registry (enabled=false)' } | ConvertTo-Json -Compress
    exit 1
}
$siblingName = if ($registry.siblingDir) { [string]$registry.siblingDir } else { 'BlackEngine-agent-skills' }
$builtinRel = if ($registry.builtinDir) { [string]$registry.builtinDir } else { 'skills/agent-skills' }

function Resolve-ModuleRoot {
    if ($Builtin) { return '' }
    if ($ModuleDir) {
        $m = [IO.Path]::GetFullPath($ModuleDir)
        if (![IO.File]::Exists((Join-Path $m 'module.json'))) { throw "ModuleDir is not a BlackEngine-agent-skills checkout: $m" }
        return $m
    }
    $sibling = [IO.Path]::GetFullPath((Join-Path (Split-Path -Parent $engine) $siblingName))
    if ([IO.File]::Exists((Join-Path $sibling 'module.json')) -and [IO.Directory]::Exists((Join-Path $sibling 'skills'))) { return $sibling }
    return ''
}
function Resolve-BuiltinRoot {
    foreach ($candidate in (Join-Path $engine $builtinRel), (Join-Path $scriptRepo $builtinRel)) {
        if ([IO.File]::Exists((Join-Path $candidate 'module.json'))) { return [IO.Path]::GetFullPath($candidate) }
    }
    throw "Built-in agent-skills snapshot missing ($builtinRel). Run tools/sync-agent-skills.ps1."
}
function Get-ModuleCommit([string]$Root) {
    if (!$Root) { return 'local' }
    if (Test-Path -LiteralPath (Join-Path $Root '.git') -PathType Container) {
        try {
            $line = @(& git -C $Root rev-parse HEAD 2>$null) | Select-Object -First 1
            if ($line -and ([string]$line).Trim() -match '^[0-9a-f]{7,40}$') { return ([string]$line).Trim() }
        } catch { }
    }
    return 'local'
}
function Get-LastJson([object[]]$Lines) {
    $rows = @($Lines | Where-Object { $_ -is [string] -and $_.Trim().StartsWith('{') })
    if ($rows.Count -eq 0) { return $null }
    return ($rows[-1] | ConvertFrom-Json -AsHashtable -DateKind String)
}
function Invoke-SkillsCli([string]$Word, [string[]]$ExtraArgs) {
    $moduleRoot = Resolve-ModuleRoot
    if ($moduleRoot) {
        $sourceRoot = $moduleRoot
        $source = 'module'
        $cliMain = Join-Path $moduleRoot 'src/main.wang'
    } else {
        $sourceRoot = Resolve-BuiltinRoot
        $source = 'builtin'
        $cliMain = Join-Path $scriptRepo 'tools/agent-skills-cli/src/main.wang'
    }
    if (![IO.File]::Exists($cliMain)) { throw "agent-skills CLI missing: $cliMain" }
    $commit = Get-ModuleCommit $moduleRoot
    if (!(Get-Command Get-Wang -ErrorAction SilentlyContinue)) { . "$PSScriptRoot/wang.ps1" }
    $wang = Get-Wang
    $argvList = [Collections.Generic.List[string]]::new()
    foreach ($a in @('run', $cliMain, '--', $Word)) { $argvList.Add([string]$a) }
    foreach ($a in $ExtraArgs) { $argvList.Add([string]$a) }
    foreach ($a in @('--module', $sourceRoot, '--commit', $commit)) { $argvList.Add([string]$a) }
    $sandbox = [IO.Path]::GetPathRoot($scriptRepo)
    if (!$sandbox) { $sandbox = [IO.Path]::DirectorySeparatorChar.ToString() }
    $oldSandbox = $env:WANG_SANDBOX
    try {
        $env:WANG_SANDBOX = $sandbox
        $lines = @(& $wang @argvList 2>&1 | ForEach-Object { [string]$_ })
        $code = $LASTEXITCODE
    } finally {
        if ($null -eq $oldSandbox) { Remove-Item Env:WANG_SANDBOX -ErrorAction SilentlyContinue } else { $env:WANG_SANDBOX = $oldSandbox }
    }
    $json = Get-LastJson $lines
    return [pscustomobject]@{ Code = $code; Json = $json; Lines = $lines; Source = $source; SourceRoot = $sourceRoot; Commit = $commit }
}
function Write-Result($Json, [int]$Code) {
    if ($null -eq $Json) {
        [ordered]@{ schema = 'blackengine.default-skills/1'; ok = $false; error = 'skills CLI returned no JSON' } | ConvertTo-Json -Compress -Depth 12
        exit 1
    }
    $Json | ConvertTo-Json -Compress -Depth 12
    if ($Json.ok -eq $true -and $Code -eq 0) { exit 0 }
    exit 1
}
function Invoke-ModuleEnsure {
    $ensureArgs = @{ Action = 'Ensure'; EngineRoot = $engine; Offline = [bool]$Offline; NoPull = [bool]$NoPull }
    if ($ModuleDir) { $ensureArgs.RepoDir = $ModuleDir }
    if ($ModuleUrl) { $ensureArgs.RepoUrl = $ModuleUrl }
    if ($ModuleBranch) { $ensureArgs.Branch = $ModuleBranch }
    $lines = @(& "$PSScriptRoot/ensure-agent-skills.ps1" @ensureArgs 2>&1 | ForEach-Object { [string]$_ })
    $res = Get-LastJson $lines
    if ($null -eq $res) { throw "ensure-agent-skills returned no JSON: $($lines -join ' | ')" }
    return $res
}
function Test-VBuilderSelected {
    if ($Skills) {
        return (@($Skills.Split(',') | ForEach-Object { $_.Trim() }) -contains 'vbuilder')
    }
    if (!$Packs) { return $true }
    return (@($Packs.Split(',') | ForEach-Object { $_.Trim() }) -contains 'core')
}
function Invoke-VBuilderEnsure {
    $vbArgs = @{ Action = 'Ensure'; EngineRoot = $engine; RepoUrl = $RepoUrl; Branch = $Branch }
    if ($RepoDir) { $vbArgs.RepoDir = $RepoDir }
    if ($NoPull) { $vbArgs.NoPull = $true }
    if ($NoBuild) { $vbArgs.NoBuild = $true }
    $lines = @(& "$PSScriptRoot/ensure-vbuilder.ps1" @vbArgs 2>&1 | ForEach-Object { [string]$_ })
    $res = Get-LastJson $lines
    if ($null -eq $res -or $res.ok -ne $true) { throw "vbuilder ensure failed: $($lines -join ' | ')" }
    return $res
}

switch ($Action) {
    'Ensure' {
        if ($SkipModuleEnsure) {
            [ordered]@{ schema = 'blackengine.agent-skills-ensure/1'; ok = $true; action = 'skipped'; note = 'SkipModuleEnsure' } | ConvertTo-Json -Compress
            exit 0
        }
        $res = Invoke-ModuleEnsure
        Write-Result $res 0
    }
    'List' {
        $extra = @()
        if ($Packs) { $extra += @('--packs', $Packs) }
        $cli = Invoke-SkillsCli 'list' $extra
        if ($null -eq $cli.Json) { Write-Result $null 1 }
        $rows = @()
        foreach ($s in @($cli.Json.skills)) {
            $rows += [ordered]@{
                id = [string]$s.name; pack = [string]$s.pack; description = [string]$s.description
                path = (Join-Path $cli.SourceRoot ([string]$s.path)); default = [bool]$s.default
            }
        }
        $out = [ordered]@{
            schema = 'blackengine.default-skills/1'; ok = [bool]$cli.Json.ok; engineRoot = $engine
            source = $cli.Source; sourceRoot = $cli.SourceRoot; moduleVersion = [string]$cli.Json.version
            skillCount = $rows.Count; skills = $rows
        }
        $out | ConvertTo-Json -Compress -Depth 8
        if ($cli.Code -eq 0) { exit 0 }
        exit 1
    }
    'Materialize' {
        $projectPath = if ($Project) { [IO.Path]::GetFullPath($Project) } else { $engine }
        $item = Get-Item -LiteralPath $projectPath -Force -ErrorAction SilentlyContinue
        if (!$item -or !$item.PSIsContainer -or $item.LinkType) { throw "Invalid project directory for default skill materialization: $projectPath" }
        $dry = [bool]$DryRun -or [bool]$SkipProjectCopy
        $ensureResult = $null
        if (!$Offline -and !$SkipVBuilderEnsure -and !$dry -and (Test-VBuilderSelected)) {
            $ensureResult = Invoke-VBuilderEnsure
        }
        $cliArgs = @('--project', $projectPath)
        if ($Agents) { $cliArgs += @('--agents', $Agents) }
        if ($Packs) { $cliArgs += @('--packs', $Packs) }
        if ($Skills) { $cliArgs += @('--skills', $Skills) }
        if ($Dirs) { $cliArgs += @('--dirs', $Dirs) }
        if ($dry) { $cliArgs += '--dry-run' }
        if ($Force) { $cliArgs += '--force' }
        $cli = Invoke-SkillsCli 'import' $cliArgs
        if ($null -eq $cli.Json) { Write-Result $null 1 }
        $cli.Json['ensure'] = $ensureResult
        $cli.Json['project'] = $projectPath
        Write-Result $cli.Json $cli.Code
    }
    'Import' {
        $projectPath = if ($Project) { [IO.Path]::GetFullPath($Project) } else { $engine }
        $item = Get-Item -LiteralPath $projectPath -Force -ErrorAction SilentlyContinue
        if (!$item -or !$item.PSIsContainer -or $item.LinkType) { throw "Invalid project directory for skill import: $projectPath" }
        $ensureResult = $null
        if (!$Offline -and !$SkipVBuilderEnsure -and !$DryRun -and (Test-VBuilderSelected)) {
            $ensureResult = Invoke-VBuilderEnsure
        }
        $cliArgs = @('--project', $projectPath)
        if ($Agents) { $cliArgs += @('--agents', $Agents) }
        if ($Packs) { $cliArgs += @('--packs', $Packs) }
        if ($Skills) { $cliArgs += @('--skills', $Skills) }
        if ($Dirs) { $cliArgs += @('--dirs', $Dirs) }
        if ($DryRun) { $cliArgs += '--dry-run' }
        if ($Force) { $cliArgs += '--force' }
        $cli = Invoke-SkillsCli 'import' $cliArgs
        if ($null -eq $cli.Json) { Write-Result $null 1 }
        $cli.Json['ensure'] = $ensureResult
        Write-Result $cli.Json $cli.Code
    }
    'Update' {
        $projectPath = if ($Project) { [IO.Path]::GetFullPath($Project) } else { $engine }
        if (!$Offline -and !$NoPull -and !$SkipModuleEnsure -and !$Builtin) { $null = Invoke-ModuleEnsure }
        $cliArgs = @('--project', $projectPath)
        if ($Skills) { $cliArgs += @('--skills', $Skills) }
        if ($Agents) { $cliArgs += @('--agents', $Agents) }
        if ($Dirs) { $cliArgs += @('--dirs', $Dirs) }
        if ($DryRun) { $cliArgs += '--dry-run' }
        if ($Force) { $cliArgs += '--force' }
        $cli = Invoke-SkillsCli 'update' $cliArgs
        Write-Result $cli.Json $cli.Code
    }
    'Check' {
        $projectPath = if ($Project) { [IO.Path]::GetFullPath($Project) } else { $engine }
        if (!$Offline -and !$NoPull -and !$SkipModuleEnsure -and !$Builtin) { $null = Invoke-ModuleEnsure }
        $cliArgs = @('--project', $projectPath)
        if ($Skills) { $cliArgs += @('--skills', $Skills) }
        if ($Agents) { $cliArgs += @('--agents', $Agents) }
        if ($Dirs) { $cliArgs += @('--dirs', $Dirs) }
        $cli = Invoke-SkillsCli 'check' $cliArgs
        Write-Result $cli.Json $cli.Code
    }
    'Verify' {
        $projectPath = if ($Project) { [IO.Path]::GetFullPath($Project) } else { $engine }
        $cli = Invoke-SkillsCli 'verify' @('--project', $projectPath)
        Write-Result $cli.Json $cli.Code
    }
    default {
        [ordered]@{ schema = 'blackengine.default-skills/1'; ok = $false; error = "Unsupported action: $Action" } | ConvertTo-Json -Compress
        exit 2
    }
}
