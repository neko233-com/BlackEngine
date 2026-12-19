#requires -Version 7.5
<#
.SYNOPSIS
    Offline BuildWorld dry-run plan for BlackEngine (24 projects: 8 platforms x 3 envs).

.DESCRIPTION
    Does not touch a BuildWorld server and never runs a build stage. For every registry project it
    resolves the default dispatcher stage through `ci/blackengine-ci.ps1 plan` (dry-run) and records
    the resulting step names; the release orchestrator is reported with its selected stage names.
#>
param(
    [string]$RegistryPath = (Join-Path $PSScriptRoot 'projects.json'),
    [string]$OutFile = ''
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'buildworld-common.ps1')
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$dispatcher = Join-Path $root 'ci/blackengine-ci.ps1'
$pwsh = if ([Environment]::ProcessPath) { [Environment]::ProcessPath } else { (Get-Process -Id $PID).Path }
$registry = Read-BuildWorldRegistry -RegistryPath $RegistryPath
$releaseText = Get-Content -LiteralPath (Join-Path $root 'ci/buildworld/pipelines/blackengine-release.pipeline.ts') -Raw

$items = @()
$failed = 0
foreach ($p in @($registry.projects)) {
    if ($p.default_stage -eq 'release') {
        $orchestratorStages = @([regex]::Matches($releaseText, "stage\('([^']+)'") | ForEach-Object { $_.Groups[1].Value })
        $items += [ordered]@{
            name          = $p.name
            platform      = $p.platform
            env           = $p.env
            default_stage = $p.default_stage
            orchestrator  = $true
            stages        = $orchestratorStages
            steps         = @()
            ok            = ($orchestratorStages -contains 'validate-selection' -and $orchestratorStages -contains 'linux')
        }
        if (-not ($orchestratorStages -contains 'validate-selection')) { $failed++ }
        continue
    }
    $text = (& $pwsh -NoProfile -NonInteractive -File $dispatcher plan -Stage $p.default_stage -Env $p.env 2>&1 | Out-String)
    $code = $LASTEXITCODE
    $plan = $null
    try { $plan = $text | ConvertFrom-Json -Depth 10 } catch { }
    $ok = ($code -eq 0 -and $null -ne $plan)
    if (-not $ok) { $failed++ }
    $items += [ordered]@{
        name          = $p.name
        platform      = $p.platform
        env           = $p.env
        default_stage = $p.default_stage
        orchestrator  = $false
        stages        = if ($plan) { @($plan.steps | ForEach-Object { $_.name }) } else { @() }
        steps         = if ($plan) { @($plan.steps | ForEach-Object { "$($_.tool) $($_.arguments -join ' ')".Trim() }) } else { @($text.Trim()) }
        ok            = $ok
    }
}

$summary = [ordered]@{
    schema   = 1
    mode     = 'dry-run'
    projects = $items.Count
    failed   = $failed
    ok       = ($failed -eq 0)
    plan     = $items
}
if ($OutFile) {
    $resolved = if ([IO.Path]::IsPathRooted($OutFile)) { $OutFile } else { Join-Path $root $OutFile }
    New-Item -ItemType Directory -Path (Split-Path -Parent $resolved) -Force | Out-Null
    [IO.File]::WriteAllText($resolved, ($summary | ConvertTo-Json -Depth 12), [Text.UTF8Encoding]::new($false))
}
$summary | ConvertTo-Json -Depth 12
if ($failed -gt 0) { exit 1 }
exit 0