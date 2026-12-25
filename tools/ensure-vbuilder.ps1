#requires -Version 7.7
# Ensure the standalone vbuilder sibling git checkout exists, is current (ff-only, clean only),
# and its native Wang CLI is built with the verified Wang Release compiler via content cache.
# Never resets, cleans, stashes or switches branches in an existing user checkout.
[CmdletBinding()]
param(
    [ValidateSet('Ensure','Verify')][string]$Action = 'Ensure',
    [string]$EngineRoot = '',
    [string]$RepoDir = '',
    [string]$RepoUrl = 'https://github.com/neko233-com/vbuilder.git',
    [ValidatePattern('^[A-Za-z0-9][A-Za-z0-9._/-]*$')][string]$Branch = 'main',
    [string]$Wang = '',
    [string]$SmokeCommand = 'spec',
    [switch]$Offline,
    [switch]$NoPull,
    [switch]$NoBuild,
    [switch]$AllowForeignOrigin
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
. "$PSScriptRoot/../scripts/build-cache.ps1"

function Get-VBuilderGit {
    foreach ($name in @('git', 'git-next')) {
        foreach ($cmd in (Get-Command $name -All -CommandType Application -ErrorAction SilentlyContinue)) {
            $version = "$(& $cmd.Source --version 2>$null)"
            if ($version -clike 'git version *' -or $version -clike 'git-next version *') { return $cmd.Source }
        }
    }
    throw 'Git is required to pull the default vbuilder skill repository.'
}

function Assert-NoReparseChain([string]$Path, [string]$Label) {
    $cursor = [IO.Path]::GetFullPath($Path)
    while ($cursor) {
        $item = Get-Item -LiteralPath $cursor -Force -ErrorAction SilentlyContinue
        if ($item) {
            if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $item.LinkType) {
                throw "Linked $Label path segment: $cursor"
            }
        }
        $parent = [IO.Path]::GetDirectoryName($cursor.TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar))
        if (!$parent -or $parent -eq $cursor) { break }
        $cursor = $parent
    }
}

function Get-NormalizedRemote([string]$Url, [string]$BaseDir) {
    $u = $Url.Trim()
    if (!$u) { throw 'Empty repository URL' }
    if ($u -notmatch '^(https?|file|ssh|git)://' -and $u -notmatch '^[^/@]+@[^/:]+:') {
        $u = [IO.Path]::GetFullPath($u, $BaseDir)
    }
    $u = $u.TrimEnd('/', '\')
    if ($u.EndsWith('.git', [StringComparison]::OrdinalIgnoreCase)) { $u = $u.Substring(0, $u.Length - 4) }
    return $u.TrimEnd('/', '\')
}

$sw = [Diagnostics.Stopwatch]::StartNew()
$defaultEngineRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$engine = [IO.Path]::GetFullPath($(if ($EngineRoot) { $EngineRoot } else { $defaultEngineRoot })).TrimEnd([IO.Path]::DirectorySeparatorChar)
if (!(Test-Path -LiteralPath $engine -PathType Container)) { throw "Engine root missing: $engine" }

$isDefaultRepoDir = [string]::IsNullOrWhiteSpace($RepoDir)
if ($isDefaultRepoDir) {
    $repo = [IO.Path]::GetFullPath((Join-Path $engine '../vbuilder'))
} else {
    $repo = [IO.Path]::GetFullPath($RepoDir)
    # For relative -RepoDir resolve against the engine root so default skills behave identically from any cwd.
    if (![IO.Path]::IsPathRooted($RepoDir)) { $repo = [IO.Path]::GetFullPath((Join-Path $engine $RepoDir)) }
}
$repo = $repo.TrimEnd([IO.Path]::DirectorySeparatorChar)
if ($repo -eq $engine) { throw 'vbuilder repository cannot be the BlackEngine root itself.' }
$relToEngine = [IO.Path]::GetRelativePath($engine, $repo)
if ($relToEngine -eq '.' -or (!$relToEngine.StartsWith('..', [StringComparison]::Ordinal) -and ![IO.Path]::IsPathRooted($relToEngine))) {
    throw "vbuilder repository must be independent of (not inside) BlackEngine: $repo"
}
$parentDir = Split-Path -Parent $repo
if (!$parentDir -or $parentDir -eq $repo -or !(Test-Path -LiteralPath $parentDir -PathType Container)) {
    [void][IO.Directory]::CreateDirectory($parentDir)
}
Assert-NoReparseChain $parentDir 'vbuilder parent'
if (Test-Path -LiteralPath $repo) { Assert-NoReparseChain $repo 'vbuilder repo' }

$git = Get-VBuilderGit
function Invoke-GitIn([string]$WorkingDir, [string[]]$GitArgs, [int]$Timeout = 300) {
    Push-Location -LiteralPath $WorkingDir
    $lines = [Collections.Generic.List[string]]::new()
    try {
        Invoke-BeProcess -FilePath $git -ArgumentList $GitArgs -TimeoutSeconds $Timeout -SlotWaitSeconds 30 | ForEach-Object { $lines.Add([string]$_) }
        return @($lines)
    } catch {
        $detail = (@($lines) -join "`n")
        throw "git $($GitArgs -join ' ') failed in ${WorkingDir}: $($_.Exception.Message)`n$detail"
    } finally { Pop-Location }
}
function Get-HeadCommit([string]$Dir) {
    return (@(Invoke-GitIn $Dir @('rev-parse', 'HEAD') 30) | Where-Object { ![string]::IsNullOrWhiteSpace($_) } | Select-Object -First 1).Trim()
}
function Test-WorktreeDirty([string]$Dir) {
    $lines = @(@(Invoke-GitIn $Dir @('status', '--porcelain', '--untracked-files=no') 60) | Where-Object { ![string]::IsNullOrWhiteSpace($_) })
    return ($lines.Count -gt 0)
}

$normalizedExpected = Get-NormalizedRemote $RepoUrl $engine
$canonicalGithubRepo = ($RepoUrl -imatch '^https://github\.com/[A-Za-z0-9][A-Za-z0-9._-]*/[A-Za-z0-9][A-Za-z0-9._-]*(\.git)?$')
$cloneSource = $RepoUrl
if ($cloneSource -notmatch '^(https?|file|ssh|git)://' -and $cloneSource -notmatch '^[^/@]+@[^/:]+:') {
    $cloneSource = [IO.Path]::GetFullPath($cloneSource, $engine)
}
$actionTaken = 'existing'
$clonedNow = $false
if (![IO.Directory]::Exists($repo)) {
    if (Test-Path -LiteralPath $repo) { throw "vbuilder path exists and is not a directory: $repo" }
    if ($Action -eq 'Verify' -or $Offline) { throw "vbuilder repository is missing (offline/verify mode): $repo" }
    if ($canonicalGithubRepo) {
        $mirrorRaw = @(& (Join-Path $PSScriptRoot 'github-mirror.ps1') -Action Resolve -Url $RepoUrl -TimeoutSeconds 5 | ForEach-Object { [string]$_ })
        $mirrorLine = @($mirrorRaw | Where-Object { $_.Trim().StartsWith('{') } | Select-Object -Last 1)
        if ($mirrorLine.Count -eq 1) {
            $mirror = $mirrorLine[0] | ConvertFrom-Json -DateKind String
            if ($mirror.ok -and [string]$mirror.cloneUrl -imatch '^https://') { $cloneSource = [string]$mirror.cloneUrl }
        }
    }
    $null = Invoke-GitIn $parentDir @('clone', '--branch', $Branch, '--single-branch', '--no-tags', $cloneSource, $repo) 600
    if ($cloneSource -cne $RepoUrl) {
        Invoke-GitIn $repo @('remote', 'set-url', 'origin', $RepoUrl) 30 | Out-Null
    }
    $actionTaken = 'cloned'
    $clonedNow = $true
}

$gitDirItem = Get-Item -LiteralPath (Join-Path $repo '.git') -Force -ErrorAction SilentlyContinue
if (!$gitDirItem -or !$gitDirItem.PSIsContainer -or $gitDirItem.LinkType) {
    throw "vbuilder must be an independent standalone git checkout (real .git directory, not a worktree/submodule file): $repo"
}
$topRaw = (@(Invoke-GitIn $repo @('rev-parse', '--show-toplevel') 30) | Where-Object { ![string]::IsNullOrWhiteSpace($_) } | Select-Object -First 1).Trim()
if ([IO.Path]::GetFullPath($topRaw) -ne $repo) { throw "vbuilder .git toplevel mismatch: $topRaw != $repo" }

$actualOrigin = (@(Invoke-GitIn $repo @('remote', 'get-url', 'origin') 30) | Where-Object { ![string]::IsNullOrWhiteSpace($_) } | Select-Object -First 1).Trim()
$normalizedActual = Get-NormalizedRemote $actualOrigin $repo
if (!$AllowForeignOrigin -and !$normalizedActual.Equals($normalizedExpected, [StringComparison]::OrdinalIgnoreCase)) {
    throw "Refusing unexpected vbuilder origin '$actualOrigin' (expected '$RepoUrl'). Pass -AllowForeignOrigin explicitly to trust it."
}

$dirty = Test-WorktreeDirty $repo
$currentBranch = (@(Invoke-GitIn $repo @('rev-parse', '--abbrev-ref', 'HEAD') 30) | Where-Object { ![string]::IsNullOrWhiteSpace($_) } | Select-Object -First 1).Trim()
$beforeCommit = Get-HeadCommit $repo
$pulled = $false
$note = ''

if ($Action -eq 'Ensure' -and !$clonedNow -and !$Offline -and !$NoPull) {
    Invoke-GitIn $repo @('fetch', '--no-tags', 'origin', $Branch) 300 | Out-Null
    if ($dirty) {
        $note = 'dirty-worktree-pull-skipped'
    } elseif ($currentBranch -cne $Branch) {
        $note = "branch-$currentBranch-pull-skipped"
    } else {
        Invoke-GitIn $repo @('merge', '--ff-only', 'FETCH_HEAD') 120 | Out-Null
        $after = Get-HeadCommit $repo
        if ($after -cne $beforeCommit) {
            $pulled = $true
            $actionTaken = 'pulled'
        } else {
            $actionTaken = 'current'
        }
    }
} elseif ($clonedNow) {
    # Fresh clone is already at the branch head.
} elseif ($Offline) {
    $note = 'offline'
} elseif ($NoPull) {
    $note = 'no-pull'
}

$commit = Get-HeadCommit $repo
$dirtyAfter = Test-WorktreeDirty $repo
$binaryPath = $null
$binarySha = $null
$buildCached = $false
$built = $false
$smokePassed = $false
$compilerSha = $null

if ($Action -eq 'Ensure' -and !$NoBuild) {
    $entry = Join-Path $repo 'src/main.wang'
    if (!(Test-Path -LiteralPath $entry -PathType Leaf)) { throw "vbuilder entry missing: $entry" }
    $wangExe = Get-Wang -WangExe $Wang
    $compilerSha = (Get-FileHash -LiteralPath $wangExe -Algorithm SHA256).Hash.ToLowerInvariant()
    $lockFile = Join-Path $repo 'wang.lock'
    if (![IO.File]::Exists($lockFile) -and !$Offline) {
        Push-Location -LiteralPath $repo
        try { Invoke-BeProcess -FilePath $wangExe -ArgumentList @('get', '.') -TimeoutSeconds 300 -SlotWaitSeconds 30 | Out-Null }
        finally { Pop-Location }
    } elseif (!$Offline) {
        Push-Location -LiteralPath $repo
        try { Invoke-BeProcess -FilePath $wangExe -ArgumentList @('get', '.') -TimeoutSeconds 300 -SlotWaitSeconds 30 | Out-Null }
        catch { Write-Verbose "wang get skipped refresh: $($_.Exception.Message)" }
        finally { Pop-Location }
    }
    $outDir = Join-Path $repo 'build/bin'
    Push-Location -LiteralPath $repo
    try {
        $builtResult = Invoke-BeBuildBin -Wang $wangExe -Entry $entry -OutDir $outDir `
            -ExtraArgs @('--backend', 'native', '--no-plugins') -TimeoutSeconds 600 -Root $repo `
            -SlotWaitSeconds 30 -CacheScope 'vbuilder-cli'
    } finally { Pop-Location }
    $built = $true
    $buildCached = [bool]$builtResult.Cached
    $binaryPath = $builtResult.Exe.FullName
    $binarySha = $builtResult.Sha256
    if ($SmokeCommand) {
        $null = Invoke-BeProcess -FilePath $binaryPath -ArgumentList @($SmokeCommand) -TimeoutSeconds 60 -SlotWaitSeconds 30
        $smokePassed = $true
    }
}

$sw.Stop()
[ordered]@{
    schema = 'blackengine.vbuilder-ensure/1'
    ok = $true
    action = $actionTaken
    note = $note
    repoDir = $repo
    siblingOfEngine = ($parentDir -eq (Split-Path -Parent $engine))
    remote = $actualOrigin
    branch = $currentBranch
    commit = $commit
    dirty = $dirtyAfter
    pulled = $pulled
    offline = [bool]$Offline
    built = $built
    buildCached = $buildCached
    binary = $binaryPath
    sha256 = $binarySha
    compilerSha256 = $compilerSha
    smoke = $smokePassed
    elapsedMs = [int]$sw.ElapsedMilliseconds
} | ConvertTo-Json -Compress -Depth 6
