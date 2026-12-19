#requires -Version 7.5
<#
.SYNOPSIS
    Register/update BlackEngine projects (platforms x dev/staging/prod) in a BuildWorld server.

.DESCRIPTION
    Reads ci/buildworld/projects.json and creates or updates each BuildWorld project with
    SCM-sourced TypeScript pipeline (`ci/buildworld/pipelines/*.pipeline.ts`) plus the
    project env var DEPLOY_ENV=<env>. Never stores secrets in the repository.
    -PlanOnly prints the action matrix without calling the server.
#>
param(
    [string]$ServerUrl = 'http://127.0.0.1:8080',
    [string]$Token = '',
    [string]$Username = 'root',
    [string]$Password = 'root',
    [string]$RegistryPath = (Join-Path $PSScriptRoot 'projects.json'),
    [string]$Platform = 'all',
    [string]$Env = 'all',
    [string]$RepoUrl = '',
    [string]$Branch = '',
    [switch]$PlanOnly,
    [switch]$SkipValidate
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'buildworld-common.ps1')

$registry = Read-BuildWorldRegistry -RegistryPath $RegistryPath
$repo = if ($RepoUrl) { $RepoUrl } else { [string]$registry.repository }
$branchName = if ($Branch) { $Branch } else { [string]$registry.branch }
$projects = @($registry.projects | Where-Object {
        ($Platform -eq 'all' -or $_.platform -eq $Platform) -and ($Env -eq 'all' -or $_.env -eq $Env)
    })
if ($projects.Count -eq 0) { throw "no registry projects match platform=$Platform env=$Env" }

if ($PlanOnly) {
    [ordered]@{
        schema   = 1
        mode     = 'plan'
        server   = $ServerUrl
        repo     = $repo
        branch   = $branchName
        projects = @($projects | ForEach-Object {
                [ordered]@{
                    name             = $_.name
                    platform         = $_.platform
                    env              = $_.env
                    action           = 'create-or-update'
                    pipeline_format  = 'typescript'
                    pipeline_source  = 'scm'
                    pipeline_scm_path = $_.pipeline_scm_path
                    env_vars         = $_.env_vars
                }
            })
    } | ConvertTo-Json -Depth 8
    exit 0
}

$authToken = Get-BuildWorldToken -ServerUrl $ServerUrl -Token $Token -Username $Username -Password $Password
$existing = @(Invoke-BuildWorldApi -ServerUrl $ServerUrl -Token $authToken -Method Get -Path '/api/projects/')
$byName = @{}
foreach ($p in $existing) { if ($p.name) { $byName[[string]$p.name] = $p } }

$results = @()
foreach ($entry in $projects) {
    $body = [ordered]@{
        name                   = $entry.name
        description            = "BlackEngine $($entry.platform) pipeline ($($entry.env))"
        repo_url               = $repo
        repo_type              = 'git'
        default_branch         = $branchName
        config                 = ''
        pipeline_format        = 'typescript'
        pipeline_source_mode   = 'scm'
        pipeline_scm_repo      = $repo
        pipeline_scm_branch    = $branchName
        pipeline_scm_path      = $entry.pipeline_scm_path
        tags                   = @('blackengine', 'buildworld', $entry.platform, $entry.env)
        enabled                = $true
    }
    $action = 'created'
    if ($byName.ContainsKey([string]$entry.name)) {
        $id = [int64]$byName[[string]$entry.name].id
        $project = Invoke-BuildWorldApi -ServerUrl $ServerUrl -Token $authToken -Method Put -Path "/api/projects/$id" -Body $body
        $action = 'updated'
    } else {
        $project = Invoke-BuildWorldApi -ServerUrl $ServerUrl -Token $authToken -Method Post -Path '/api/projects/' -Body $body
        $action = 'created'
    }
    $projectId = [int64]$project.id
    foreach ($name in $entry.env_vars.Keys) {
        $envBody = [ordered]@{
            scope       = 'project'
            project_id  = $projectId
            name        = [string]$name
            value       = [string]$entry.env_vars[$name]
            is_secret   = $false
            description = 'BlackEngine environment binding from ci/buildworld/projects.json'
        }
        Invoke-BuildWorldApi -ServerUrl $ServerUrl -Token $authToken -Method Post -Path '/api/env-vars/' -Body $envBody | Out-Null
    }
    $validated = $null
    if (-not $SkipValidate) {
        $validated = Invoke-BuildWorldApi -ServerUrl $ServerUrl -Token $authToken -Method Post -Path "/api/projects/$projectId/validate"
        if (-not $validated.valid) { throw "project $($entry.name) pipeline validation failed" }
    }
    $results += [ordered]@{
        name      = $entry.name
        id        = $projectId
        action    = $action
        platform  = $entry.platform
        env       = $entry.env
        validated = if ($null -eq $validated) { $null } else { [bool]$validated.valid }
        stages    = if ($null -eq $validated) { $null } else { $validated.stages }
        steps     = if ($null -eq $validated) { $null } else { $validated.steps }
    }
}

[ordered]@{
    schema   = 1
    mode     = 'apply'
    server   = $ServerUrl
    repo     = $repo
    branch   = $branchName
    count    = $results.Count
    projects = $results
} | ConvertTo-Json -Depth 8