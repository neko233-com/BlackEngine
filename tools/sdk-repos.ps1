#requires -Version 7.5
<#
.SYNOPSIS
Unity-UPM-style sibling package registry for optional BlackEngine SDKs.
#>
param(
    [ValidateSet('list','status','ensure')][string]$Action = 'list',
    [string]$Macro = 'all',
    [string]$SiblingRoot = '',
    [string]$Branch = 'main',
    [switch]$DryRun
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$repoRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$manifest = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'sdk-repos.json') -Raw | ConvertFrom-Json -AsHashtable -DateKind String
if ([string]$manifest.format -cne 'be.sdk-repos/1') { throw 'Invalid sdk-repos manifest' }
$base = if ($SiblingRoot) { [IO.Path]::GetFullPath($SiblingRoot) } else { [IO.Path]::GetFullPath((Join-Path $repoRoot '..')) }
$prefix = $base.TrimEnd([IO.Path]::DirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar

function Emit([object]$Value) { $Value | ConvertTo-Json -Compress -Depth 6 }
function Assert-SafeDir([string]$Path, [string]$Label) {
    if ($Path.Contains('..') -or $Path.Contains("`0")) { throw "path_escape:$Label" }
    $full = [IO.Path]::GetFullPath($Path)
    if (!$full.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) { throw "path_escape:$Label" }
    return $full
}
function Git-Command([string[]]$GitArgs, [string]$WorkDir = '') {
    $psi = [Diagnostics.ProcessStartInfo]::new('git')
    foreach ($a in $GitArgs) { $psi.ArgumentList.Add($a) }
    $psi.WorkingDirectory = if ($WorkDir) { $WorkDir } else { $repoRoot }
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.UseShellExecute = $false
    $p = [Diagnostics.Process]::Start($psi)
    $out = $p.StandardOutput.ReadToEnd()
    $err = $p.StandardError.ReadToEnd()
    $p.WaitForExit()
    return [pscustomobject]@{ Code = $p.ExitCode; Out = $out.Trim(); Err = $err.Trim() }
}

$selected = @($manifest.packages)
if ($Action -ceq 'ensure' -and $Macro -ceq 'all') {
    # Do not make the batch installer depend on an unpublished repository.
    $selected = @($selected | Where-Object { $_['explicitOnly'] -ne $true })
}
if ($Macro -cne 'all') {
    $wanted = @($Macro -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' })
    $selected = @($manifest.packages | Where-Object { $wanted -ccontains $_.macro })
    if ($selected.Count -ne $wanted.Count) { throw "unknown_macro_request:$Macro" }
}

if ($Action -ceq 'list') {
    Emit ([ordered]@{
        ok = $true; format = 'be.sdk-repos/1'; siblingRoot = $base; branch = $manifest.branch
        packages = @($selected | ForEach-Object {
            [ordered]@{ macro = $_.macro; repo = $_.repo; url = $_.url; path = (Join-Path $base $_.repo) }
        })
    })
    return
}

$rows = [System.Collections.Generic.List[object]]::new()
foreach ($pkg in $selected) {
    $dir = Assert-SafeDir (Join-Path $base $pkg.repo) 'repo'
    $item = Get-Item -LiteralPath $dir -Force -ErrorAction SilentlyContinue
    $present = $null -ne $item
    $origin = ''
    $head = ''
    $dirty = $false
    if ($present) {
        if ($item -isnot [IO.DirectoryInfo] -or $item.LinkType) { throw "symlink_rejected:$($pkg.repo)" }
        if (Test-Path -LiteralPath (Join-Path $dir '.git')) {
            $origin = (Git-Command @('remote','get-url','origin') $dir).Out
            $head = (Git-Command @('rev-parse','--short','--verify','--quiet','HEAD') $dir).Out
            $dirty = ((Git-Command @('status','--porcelain') $dir).Out -ne '')
        }
    }
    $cloned = $false
    if ($Action -ceq 'ensure' -and !$present) {
        if ($DryRun) {
            $cloned = $true
        } else {
            if ($pkg.url.StartsWith('https://github.com/')) {
                $mirror = Join-Path $PSScriptRoot 'github-mirror.ps1'
                $line = @(pwsh -NoProfile -File $mirror -Action GitClone -Url $pkg.url -OutFile $dir -Branch $Branch |
                    Where-Object { $_ -is [string] -and $_.TrimStart().StartsWith('{') } | Select-Object -Last 1)
                if ($line.Count -ne 1) { throw "clone_failed:$($pkg.macro):mirror_no_report" }
                $report = $line[0] | ConvertFrom-Json -AsHashtable -DateKind String
                if ($report.ok -ne $true -or $report.origin -cne $pkg.url) {
                    throw "clone_failed:$($pkg.macro):mirror_origin_mismatch"
                }
            } else {
                $res = Git-Command @('clone','--depth','1','--branch',$Branch,$pkg.url,$dir)
                if ($res.Code -ne 0) { throw "clone_failed:$($pkg.macro):$($res.Err)" }
            }
            $cloned = $true
            $present = $true
            $origin = (Git-Command @('remote','get-url','origin') $dir).Out
            $head = (Git-Command @('rev-parse','--short','HEAD') $dir).Out
        }
    }
    if ($present -and $origin -and $origin -cne $pkg.url) {
        throw "origin_mismatch:$($pkg.macro):expected=$($pkg.url):actual=$origin"
    }
    if ($Action -ceq 'ensure' -and $present -and !$origin) {
        throw "unlinked_local_dir:$($pkg.repo); initialize git with official origin '$($pkg.url)' or move the directory aside before ensure"
    }
    $rows.Add([ordered]@{
        macro = $pkg.macro; repo = $pkg.repo; path = $dir; url = $pkg.url
        present = $present; cloned = $cloned; originVerified = ($origin -ceq $pkg.url)
        head = $head; dirty = $dirty
    })
}
Emit ([ordered]@{
    ok = $true; format = 'be.sdk-repos/1'; action = $Action; dryRun = [bool]$DryRun
    siblingRoot = $base; packages = @($rows)
})
