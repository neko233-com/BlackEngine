#requires -Version 7.5
# Offline fixture. Git runs only in a fresh leased repository.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/guard.ps1"
. "$PSScriptRoot/sync-main.ps1"
$git = Get-BeSyncGit
$transport = ${function:Invoke-BeSyncTool}
$meta = @{nameWithOwner='neko233-com/BlackEngine'; visibility='PUBLIC'; defaultBranchRef=@{name='main'}}
$canonical = 'https://github.com/neko233-com/BlackEngine'
$url = "$canonical.git"
$script:fetches = 0
function Get-BeSyncRemote { return $script:meta }
function Invoke-BeSyncTool([string]$Exe,[string[]]$Arguments) {
    if ($Exe -cne $script:git) { throw 'Unexpected executable' }
    if ($Arguments[0] -eq 'fetch') {
        # Only fetch from a local synthetic ref. Leave the validated URL untouched.
        if ($Arguments[-2] -cne 'origin' -or $Arguments[-1] -cne 'refs/heads/main:refs/remotes/origin/main') {
            throw 'Unexpected fetch target'
        }
        $script:fetches++
        $Arguments = @('fetch','--no-tags','--no-auto-maintenance','.','+refs/test/source:refs/remotes/origin/main')
    }
    & $script:transport $Exe $Arguments
}
function Invoke-FixtureGit { Invoke-BeSyncTool $script:git $args }
function New-FixtureObject([string]$Name,[string]$Parent='') {
    $identity = 'Fixture <fixture@example.invalid> 1700000000 +0000'
    $line = if ($Parent) { "parent $Parent`n" } else { '' }
    $content = "tree $tree`n${line}author $identity`ncommitter $identity`n`n$Name`n"
    [IO.File]::WriteAllText("$($lease.FullName)/object",$content)
    Invoke-FixtureGit hash-object -w -t commit ../object
}
function Assert-SyncRefusal([string]$Reason,[bool]$BeforeFetch=$true) {
    $previous = Invoke-FixtureGit rev-parse HEAD
    $count = $script:fetches
    try { Sync-BeMain | Out-Null; throw 'Unexpected sync success' }
    catch { if ($_.Exception.Message -notlike "$Reason*") { throw } }
    if ((Invoke-FixtureGit rev-parse HEAD) -ne $previous -or ($BeforeFetch -and $count -ne $script:fetches)) {
        throw "Side effect in refusal: $Reason"
    }
}
$lease = New-BeRunCache
$old = @{}
try {
    foreach ($name in 'GIT_CONFIG_GLOBAL','GIT_CONFIG_NOSYSTEM','GIT_ALLOW_PROTOCOL','GIT_CONFIG_COUNT',
        'GIT_DIR','GIT_COMMON_DIR','GIT_WORK_TREE','GIT_INDEX_FILE','GIT_OBJECT_DIRECTORY','GIT_ALTERNATE_OBJECT_DIRECTORIES') {
        $old[$name] = [Environment]::GetEnvironmentVariable($name)
        Remove-Item -LiteralPath "Env:$name" -ErrorAction SilentlyContinue
    }
    $env:GIT_CONFIG_GLOBAL = "$($lease.FullName)/config"
    $env:GIT_CONFIG_NOSYSTEM = '1'
    $env:GIT_ALLOW_PROTOCOL = 'file'
    $dir = [IO.Directory]::CreateDirectory("$($lease.FullName)/fixture")
    Push-Location -LiteralPath $dir.FullName
    try {
        [void](Invoke-FixtureGit init --quiet -b main)
        $tree = Invoke-FixtureGit write-tree
        $a = New-FixtureObject base
        $b = New-FixtureObject next $a
        $c = New-FixtureObject other $a
        [void](Invoke-FixtureGit update-ref refs/heads/main $a)
        [void](Invoke-FixtureGit update-ref refs/test/source $a)
        [void](Invoke-FixtureGit remote add origin $url)
        foreach ($visibility in 'PRIVATE','INTERNAL','public','') {
            $meta.visibility = $visibility
            Assert-SyncRefusal 'Expected public'
        }
        $meta.visibility = 'PUBLIC'
        foreach ($repo in 'other/BlackEngine','neko233-com/BlackEngine-dev','neko233-com/blackengine','NEKO233-COM/BlackEngine') {
            $meta.nameWithOwner = $repo
            Assert-SyncRefusal 'Expected public'
        }
        $meta.nameWithOwner = 'neko233-com/BlackEngine'
        foreach ($branch in 'other','Main','') {
            $meta.defaultBranchRef.name = $branch
            Assert-SyncRefusal 'Expected public'
        }
        $meta.defaultBranchRef.name = 'main'
        # Without pushurl, both endpoints follow url. Matching each other
        # is insufficient if they both point at an unapproved repository.
        foreach ($wrong in 'https://github.com/other/BlackEngine','https://github.com/neko233-com/blackengine') {
            [void](Invoke-FixtureGit remote set-url origin $wrong)
            Assert-SyncRefusal 'Unexpected origin'
        }
        [void](Invoke-FixtureGit remote set-url origin $canonical)
        if ((Sync-BeMain | ConvertFrom-Json).status -cne 'current') { throw 'Canonical URL rejected' }
        [void](Invoke-FixtureGit remote set-url --push origin $canonical)
        [void](Invoke-FixtureGit remote set-url --add origin $url)
        Assert-SyncRefusal 'Unexpected origin'
        [void](Invoke-FixtureGit config --replace-all remote.origin.url $url)
        # Both spellings are valid alone but fetch and push must match exactly.
        Assert-SyncRefusal 'Unexpected origin'
        [void](Invoke-FixtureGit remote set-url --push origin https://example.invalid/repo)
        Assert-SyncRefusal 'Unexpected origin'
        [void](Invoke-FixtureGit remote set-url --push origin $url)
        [void](Invoke-FixtureGit remote set-url --push --add origin $canonical)
        Assert-SyncRefusal 'Unexpected origin'
        [void](Invoke-FixtureGit config --replace-all remote.origin.pushurl $url)
        $draft = "$($dir.FullName)/draft"
        [IO.File]::WriteAllText($draft,'keep')
        if ((Sync-BeMain | ConvertFrom-Json).status -ne 'current') { throw 'Current dirty main rejected' }
        [void](Invoke-FixtureGit update-ref refs/test/source $b)
        Assert-SyncRefusal 'Local edits' $false
        if ([IO.File]::ReadAllText($draft) -cne 'keep') { throw 'Draft changed' }
        Remove-Item -LiteralPath $draft
        $advanced = Sync-BeMain | ConvertFrom-Json
        if ($advanced.status -ne 'advanced' -or $advanced.advanced -ne 1 -or $advanced.head -ne $b) {
            throw 'Fast-forward failed'
        }
        [void](Invoke-FixtureGit update-ref refs/test/source $a)
        if ((Sync-BeMain | ConvertFrom-Json).status -ne 'ahead') { throw 'Local commits not preserved' }
        [void](Invoke-FixtureGit update-ref refs/test/source $c)
        Assert-SyncRefusal 'Local main diverged' $false
        'PASS PUBLIC, exact owner/name and default branch, single matching origin URLs, current dirty, behind dirty, fast-forward, ahead, divergence'
    } finally { Pop-Location }
} finally {
    foreach ($name in $old.Keys) {
        if ($null -eq $old[$name]) { Remove-Item -LiteralPath "Env:$name" -ErrorAction SilentlyContinue }
        else { [Environment]::SetEnvironmentVariable($name,$old[$name]) }
    }
    Close-BeRunCache $lease
}
