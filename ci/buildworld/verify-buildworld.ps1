#requires -Version 7.5
<#
.SYNOPSIS
    Verify BlackEngine BuildWorld pipeline definitions (static + live BuildWorld validation).

.DESCRIPTION
    Static checks always run: registry consistency, pipeline files exist, required parameters
    (DEPLOY_ENV, BE_HOT_FULL, RUN_* flags) are declared, and every non-orchestrator default stage
    resolves through ci/blackengine-ci.ps1 plan.
    Unless -StaticOnly, every pipeline source is submitted to a real BuildWorld server via
    POST /api/pipeline-validation and must return valid=true.
#>
param(
    [string]$ServerUrl = 'http://127.0.0.1:8080',
    [string]$Token = '',
    [string]$Username = 'root',
    [string]$Password = 'root',
    [string]$RegistryPath = (Join-Path $PSScriptRoot 'projects.json'),
    [switch]$StaticOnly,
    [string]$OutFile = ''
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'buildworld-common.ps1')
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$dispatcher = Join-Path $root 'ci/blackengine-ci.ps1'
$pwsh = if ([Environment]::ProcessPath) { [Environment]::ProcessPath } else { (Get-Process -Id $PID).Path }

$registry = Read-BuildWorldRegistry -RegistryPath $RegistryPath
$checks = [System.Collections.Generic.List[object]]::new()
$failed = 0
function Add-Check([string]$Name, [bool]$Ok, [string]$Detail = '') {
    if (-not $Ok) { $script:failed++ }
    $script:checks.Add([ordered]@{ name = $Name; ok = $Ok; detail = $Detail })
}

$projects = @($registry.projects)
Add-Check 'registry projects = 24 (8 platforms x 3 envs)' ($projects.Count -eq 24) "count=$($projects.Count)"
$names = @($projects | ForEach-Object { $_.name })
Add-Check 'registry project names unique' (($names | Select-Object -Unique).Count -eq $names.Count)
foreach ($envName in @('dev', 'staging', 'prod')) {
    Add-Check "registry covers env $envName" (@($projects | Where-Object { $_.env -eq $envName }).Count -eq 8)
}
$pipelinePaths = @($projects | ForEach-Object { $_.pipeline_scm_path } | Select-Object -Unique)
Add-Check 'registry references 8 pipeline files' ($pipelinePaths.Count -eq 8) ($pipelinePaths -join ',')

$knownStages = @()
$dispatcherText = Get-Content -LiteralPath $dispatcher -Raw
if ($dispatcherText -match "\`$known = '([^']+)'") {
    $knownStages = @(($Matches[1] -split ',') | ForEach-Object { $_.Trim() } | Where-Object { $_ })
}
Add-Check 'dispatcher known stages parsed' ($knownStages.Count -ge 20) ($knownStages -join ',')

$pipelineSources = @{}
foreach ($rel in $pipelinePaths) {
    $full = Join-Path $root $rel
    $exists = Test-Path -LiteralPath $full
    Add-Check "pipeline exists: $rel" $exists
    if ($exists) { $pipelineSources[$rel] = Get-Content -LiteralPath $full -Raw }
}
$commonText = $pipelineSources['ci/buildworld/pipelines/blackengine-common.pipeline.ts']
Add-Check 'common declares DEPLOY_ENV choice dev/staging/prod' ($commonText -match "DEPLOY_ENV" -and $commonText -match "'dev', 'staging', 'prod'")
Add-Check 'common declares BE_HOT_FULL' ($commonText -match "parameter\('BE_HOT_FULL', 'boolean'")
foreach ($stageName in @('check', 'test', 'gate', 'all', 'pack', 'shader-lint', 'shader-probe', 'shader-verify', 'hot')) {
    Add-Check "common STAGE exposes $stageName" ($commonText -match "'$stageName'")
}
$linuxText = $pipelineSources['ci/buildworld/pipelines/blackengine-linux.pipeline.ts']
Add-Check 'linux exposes LINUX_STAGE gate' ($linuxText -match "'gate'" -and $linuxText -match "parameter\('LINUX_STAGE'")
Add-Check 'linux declares BE_HOT_FULL' ($linuxText -match "parameter\('BE_HOT_FULL', 'boolean'")
$releaseText = $pipelineSources['ci/buildworld/pipelines/blackengine-release.pipeline.ts']
foreach ($flag in @('RUN_WINDOWS', 'RUN_ANDROID', 'RUN_IOS', 'RUN_WEB', 'RUN_HOT_UPDATE', 'RUN_LINUX', 'BE_HOT_FULL')) {
    Add-Check "release declares $flag" ($releaseText -match "parameter\('$flag', 'boolean'")
}
Add-Check 'release RUN_LINUX defaults false' ($releaseText -match "parameter\('RUN_LINUX', 'boolean', \{ default: false")
Add-Check 'release no external job dispatch' ($releaseText -notmatch 'build job:')
$hotText = $pipelineSources['ci/buildworld/pipelines/blackengine-hot-update.pipeline.ts']
Add-Check 'hot declares BE_HOT_FULL' ($hotText -match "parameter\('BE_HOT_FULL', 'boolean'")
Add-Check 'hot writes build/ci/<env>' ($hotText -match "Join-Path 'build/ci'")
foreach ($rel in $pipelineSources.Keys) {
    Add-Check "$rel uses pwsh steps" ($pipelineSources[$rel] -match "'pwsh'")
    Add-Check "$rel has no legacy CI reference" ($pipelineSources[$rel] -notmatch ('Jen' + 'kins'))
}

$planProjects = @()
foreach ($p in $projects) {
    if ($p.default_stage -eq 'release') {
        Add-Check "release project $($p.name) uses orchestrator stages" ($releaseText -match "stage\('validate-selection'" -and $releaseText -match "stage\('linux'")
        $planProjects += [ordered]@{ name = $p.name; platform = $p.platform; env = $p.env; default_stage = $p.default_stage; dispatcher = $null; orchestrator = $true }
        continue
    }
    Add-Check "$($p.name) default_stage '$($p.default_stage)' is a dispatcher stage" ($knownStages -contains $p.default_stage)
    $text = (& $pwsh -NoProfile -NonInteractive -File $dispatcher plan -Stage $p.default_stage -Env $p.env 2>&1 | Out-String)
    $code = $LASTEXITCODE
    $ok = $code -eq 0
    if ($ok) {
        try { $plan = $text | ConvertFrom-Json -Depth 10 } catch { $ok = $false; $plan = $null }
    } else { $plan = $null }
    Add-Check "$($p.name) dispatcher plan exits 0" $ok ($text.Trim())
    $planProjects += [ordered]@{
        name          = $p.name
        platform      = $p.platform
        env           = $p.env
        default_stage = $p.default_stage
        dispatcher    = if ($plan) { @($plan.steps | ForEach-Object { $_.name }) } else { @() }
        orchestrator  = $false
    }
}

$live = @()
if (-not $StaticOnly) {
    $authToken = Get-BuildWorldToken -ServerUrl $ServerUrl -Token $Token -Username $Username -Password $Password
    foreach ($rel in ($pipelinePaths | Sort-Object)) {
        $source = $pipelineSources[$rel]
        $result = Invoke-BuildWorldApi -ServerUrl $ServerUrl -Token $authToken -Method Post -Path '/api/pipeline-validation' -Body @{ source = $source }
        Add-Check "buildworld validates $rel" ([bool]$result.valid) ($result.errors -join '; ')
        $live += [ordered]@{
            pipeline   = $rel
            valid      = [bool]$result.valid
            format     = $result.format
            stages     = $result.stages
            steps      = $result.steps
            parameters = @($result.parameters | ForEach-Object { $_.name })
        }
    }
}

$summary = [ordered]@{
    schema    = 1
    mode      = if ($StaticOnly) { 'static' } else { 'buildworld-server' }
    server    = if ($StaticOnly) { $null } else { $ServerUrl }
    ok        = ($failed -eq 0)
    checks    = $checks.Count
    failed    = $failed
    failures  = @($checks | Where-Object { -not $_.ok })
    pipelines = $live
    projects  = $planProjects
}
if ($OutFile) {
    $resolved = if ([IO.Path]::IsPathRooted($OutFile)) { $OutFile } else { Join-Path $root $OutFile }
    New-Item -ItemType Directory -Path (Split-Path -Parent $resolved) -Force | Out-Null
    [IO.File]::WriteAllText($resolved, ($summary | ConvertTo-Json -Depth 12), [Text.UTF8Encoding]::new($false))
}
$summary | ConvertTo-Json -Depth 12
if ($failed -gt 0) { exit 1 }
exit 0