#requires -Version 7.7
# Ensure the BlackEngine-agent-skills module checkout exists as a sibling of the engine
# and is current (clean main only, ff-only). Never resets, cleans, stashes or switches
# branches in an existing user checkout. Outputs one line of JSON:
# blackengine.agent-skills-ensure/1
[CmdletBinding()]
param(
    [ValidateSet('Ensure', 'Verify')][string]$Action = 'Ensure',
    [string]$EngineRoot = '',
    [string]$RepoDir = '',
    [string]$RepoUrl = '',
    [string]$Branch = '',
    [switch]$Offline,
    [switch]$NoPull,
    [switch]$AllowForeignOrigin
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$defaultEngine = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$engine = [IO.Path]::GetFullPath($(if ($EngineRoot) { $EngineRoot } else { $defaultEngine })).TrimEnd([IO.Path]::DirectorySeparatorChar)
if (!(Test-Path -LiteralPath $engine -PathType Container)) { throw "Engine root missing: $engine" }

$registryPath = Join-Path $engine 'tools/agent-skills.json'
if (![IO.File]::Exists($registryPath)) { $registryPath = Join-Path $PSScriptRoot 'agent-skills.json' }
$registry = Get-Content -LiteralPath $registryPath -Raw | ConvertFrom-Json -AsHashtable -DateKind String
if ($registry.format -cne 'be.agent-skills-module/1') { throw 'Invalid agent-skills registry' }
if (!$RepoUrl) { $RepoUrl = [string]$registry.url }
if (!$Branch) { $Branch = [string]$registry.branch }
$siblingName = if ($registry.siblingDir) { [string]$registry.siblingDir } else { 'BlackEngine-agent-skills' }

function Get-GitBin {
    foreach ($name in @('git', 'git-next')) {
        foreach ($cmd in (Get-Command $name -All -CommandType Application -ErrorAction SilentlyContinue)) {
            $v = "$(& $cmd.Source --version 2>$null)"
            if ($v -clike 'git version *' -or $v -clike 'git-next version *') { return $cmd.Source }
        }
    }
    throw 'Git is required to ensure the BlackEngine-agent-skills module.'
}
function Assert-NoReparseChain([string]$Path, [string]$Label) {
    $cursor = [IO.Path]::GetFullPath($Path)
    while ($cursor) {
        $item = Get-Item -LiteralPath $cursor -Force -ErrorAction SilentlyContinue
        if ($item -and (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $item.LinkType)) {
            throw "Linked $Label path segment: $cursor"
        }
        $parent = [IO.Path]::GetDirectoryName($cursor.TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar))
        if (!$parent -or $parent -eq $cursor) { break }
        $cursor = $parent
    }
}
function Get-NormalizedRemote([string]$Url, [string]$BaseDir) {
    $u = $Url.Trim()
    if (!$u) { throw 'Empty repository URL' }
    if ($u -notmatch '^(https?|file|ssh|git)://' -and $u -notmatch '^[^/@]+@[^/:]+:') { $u = [IO.Path]::GetFullPath($u, $BaseDir) }
    $u = $u.TrimEnd('/', '\')
    if ($u.EndsWith('.git', [StringComparison]::OrdinalIgnoreCase)) { $u = $u.Substring(0, $u.Length - 4) }
    return $u.TrimEnd('/', '\')
}
function Invoke-GitIn([string]$Dir, [string[]]$GitArgs) {
    Push-Location -LiteralPath $Dir
    try {
        $psi = [Diagnostics.ProcessStartInfo]::new($git)
        foreach ($a in $GitArgs) { $psi.ArgumentList.Add($a) }
        $psi.WorkingDirectory = $Dir
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $psi.UseShellExecute = $false
        $p = [Diagnostics.Process]::Start($psi)
        $out = $p.StandardOutput.ReadToEnd()
        $err = $p.StandardError.ReadToEnd()
        $p.WaitForExit()
        if ($p.ExitCode -ne 0) { throw "git $($GitArgs -join ' ') failed in ${Dir}: $($err.Trim())" }
        return @($out -split "`r?`n" | Where-Object { $_ -ne '' })
    } finally { Pop-Location }
}

if (!$RepoDir) {
    $repo = [IO.Path]::GetFullPath((Join-Path $engine "../$siblingName"))
} else {
    $repo = [IO.Path]::GetFullPath($RepoDir)
    if (![IO.Path]::IsPathRooted($RepoDir)) { $repo = [IO.Path]::GetFullPath((Join-Path $engine $RepoDir)) }
}
$repo = $repo.TrimEnd([IO.Path]::DirectorySeparatorChar)
if ($repo -eq $engine) { throw 'agent-skills module cannot be the BlackEngine root itself.' }
$relToEngine = [IO.Path]::GetRelativePath($engine, $repo)
if ($relToEngine -eq '.' -or (!$relToEngine.StartsWith('..', [StringComparison]::Ordinal) -and ![IO.Path]::IsPathRooted($relToEngine))) {
    throw "agent-skills module must be independent of (not inside) BlackEngine: $repo"
}
$parentDir = Split-Path -Parent $repo
if (!$parentDir -or $parentDir -eq $repo -or !(Test-Path -LiteralPath $parentDir -PathType Container)) {
    [void][IO.Directory]::CreateDirectory($parentDir)
}
Assert-NoReparseChain $parentDir 'agent-skills parent'
if (Test-Path -LiteralPath $repo) { Assert-NoReparseChain $repo 'agent-skills repo' }

$git = Get-GitBin
$normalizedExpected = Get-NormalizedRemote $RepoUrl $engine
$actionTaken = 'existing'
$clonedNow = $false
$note = ''
if (![IO.Directory]::Exists($repo)) {
    if (Test-Path -LiteralPath $repo) { throw "agent-skills path exists and is not a directory: $repo" }
    if ($Action -eq 'Verify' -or $Offline) { throw "agent-skills module repository is missing (offline/verify mode): $repo" }
    [void](Invoke-GitIn $parentDir @('clone', '--branch', $Branch, '--single-branch', '--no-tags', $RepoUrl, $repo))
    $actionTaken = 'cloned'
    $clonedNow = $true
}
$gitDirItem = Get-Item -LiteralPath (Join-Path $repo '.git') -Force -ErrorAction SilentlyContinue
if (!$gitDirItem -or !$gitDirItem.PSIsContainer -or $gitDirItem.LinkType) {
    throw "agent-skills module must be an independent standalone git checkout (real .git directory, not a worktree/submodule file): $repo"
}
$top = ((Invoke-GitIn $repo @('rev-parse', '--show-toplevel')) | Select-Object -First 1)
if ([IO.Path]::GetFullPath($top) -ne $repo) { throw "agent-skills .git toplevel mismatch: $top != $repo" }
$actualOrigin = ((Invoke-GitIn $repo @('remote', 'get-url', 'origin')) | Select-Object -First 1)
$normalizedActual = Get-NormalizedRemote $actualOrigin $repo
if (!$AllowForeignOrigin -and !$normalizedActual.Equals($normalizedExpected, [StringComparison]::OrdinalIgnoreCase)) {
    throw "Refusing unexpected agent-skills origin '$actualOrigin' (expected '$RepoUrl'). Pass -AllowForeignOrigin explicitly to trust it."
}
function Test-Dirty {
    $lines = @(Invoke-GitIn $repo @('status', '--porcelain', '--untracked-files=no'))
    return ($lines.Count -gt 0)
}
function Get-Head { return ((Invoke-GitIn $repo @('rev-parse', 'HEAD')) | Select-Object -First 1).Trim() }

$dirty = Test-Dirty
$branch = ((Invoke-GitIn $repo @('rev-parse', '--abbrev-ref', 'HEAD')) | Select-Object -First 1).Trim()
$before = Get-Head
$pulled = $false
if ($Action -eq 'Ensure' -and !$clonedNow -and !$Offline -and !$NoPull) {
    [void](Invoke-GitIn $repo @('fetch', '--no-tags', 'origin', $Branch))
    if ($dirty) {
        $note = 'dirty-worktree-pull-skipped'
    } elseif ($branch -cne $Branch) {
        $note = "branch-$branch-pull-skipped"
    } else {
        [void](Invoke-GitIn $repo @('merge', '--ff-only', 'FETCH_HEAD'))
        $after = Get-Head
        if ($after -cne $before) { $pulled = $true; $actionTaken = 'pulled' } else { $actionTaken = 'current' }
    }
} elseif ($clonedNow) {
    # Fresh clone already at branch head.
} elseif ($Offline) {
    $note = 'offline'
} elseif ($NoPull) {
    $note = 'no-pull'
}
$commit = Get-Head
$dirtyAfter = Test-Dirty
[ordered]@{
    schema = 'blackengine.agent-skills-ensure/1'
    ok = $true
    action = $actionTaken
    note = $note
    repoDir = $repo
    siblingOfEngine = ($parentDir -eq (Split-Path -Parent $engine))
    remote = $actualOrigin
    branch = $branch
    commit = $commit
    dirty = $dirtyAfter
    pulled = $pulled
    offline = [bool]$Offline
} | ConvertTo-Json -Compress -Depth 6
