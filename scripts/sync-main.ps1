#requires -Version 7.5
# Public neko233-com/BlackEngine only. Preserve all local edits.
[CmdletBinding()]
param()

function Get-BeSyncGit {
    if (!$IsWindows) { return (Get-Command git -CommandType Application | Select-Object -First 1).Source }
    $git = Get-Command git.exe -All | Where-Object {
        $_.FileVersionInfo.ProductName -eq 'Git' -or $_.FileVersionInfo.FileDescription -eq 'Git for Windows'
    } | Select-Object -First 1
    if (!$git) { throw 'Git for Windows required' }
    foreach ($arch in 'mingw64','ucrt64') {
        $direct = Join-Path (Split-Path $git.Source) "../$arch/bin/git.exe"
        if ([IO.File]::Exists($direct)) { return (Get-Item -LiteralPath $direct).FullName }
    }
    return $git.Source
}

function Invoke-BeSyncTool([string]$Exe,[string[]]$Arguments) {
    $start = [Diagnostics.ProcessStartInfo]::new($Exe)
    $start.WorkingDirectory = $PWD.Path
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardOutput = $start.RedirectStandardError = $true
    if ($null -ne $start.PSObject.Properties['KillOnParentExit']) { $start.KillOnParentExit = $true }
    $start.Environment['GIT_TERMINAL_PROMPT'] = '0'
    $start.Environment['GCM_INTERACTIVE'] = 'never'
    $start.Environment['GH_PROMPT_DISABLED'] = '1'
    $start.Environment['GH_HOST'] = 'github.com'
    foreach ($arg in $Arguments) { $start.ArgumentList.Add($arg) }
    $p = [Diagnostics.Process]::Start($start)
    try {
        $out = $p.StandardOutput.ReadToEndAsync()
        $err = $p.StandardError.ReadToEndAsync()
        $op = "$([IO.Path]::GetFileNameWithoutExtension($Exe)) $($Arguments[0])"
        if (!$p.WaitForExit(30000)) {
            $p.Kill($true)
            [void]$p.WaitForExit(5000)
            throw "$op timed out"
        }
        if ($p.ExitCode) { throw "$op failed (exit $($p.ExitCode))" }
        return $out.GetAwaiter().GetResult().TrimEnd([char[]]"`r`n")
    } finally { $p.Dispose() }
}

function Get-BeSyncRemote {
    Invoke-BeSyncTool (Get-Command gh -CommandType Application | Select-Object -First 1).Source @('repo','view','neko233-com/BlackEngine',
        '--json','nameWithOwner,visibility,defaultBranchRef') | ConvertFrom-Json -AsHashtable
}

function Assert-BeMainOrigin([string]$Git) {
    $allowed = @('https://github.com/neko233-com/BlackEngine','https://github.com/neko233-com/BlackEngine.git')
    $url = Invoke-BeSyncTool $Git @('remote','get-url','--all','origin')
    $push = Invoke-BeSyncTool $Git @('remote','get-url','--push','--all','origin')
    if ($url -cnotin $allowed -or $push -cne $url) { throw 'Unexpected origin fetch or push URL' }
    $meta = Get-BeSyncRemote
    if ($meta.nameWithOwner -isnot [string] -or $meta.nameWithOwner -cne 'neko233-com/BlackEngine' -or
        $meta.visibility -isnot [string] -or $meta.visibility -cne 'PUBLIC' -or
        $meta.defaultBranchRef.name -isnot [string] -or $meta.defaultBranchRef.name -cne 'main') {
        throw 'Expected public neko233-com/BlackEngine with default main'
    }
}

function Update-BeSyncTracking([string]$Git) {
    [void](Invoke-BeSyncTool $Git @('fetch','--quiet','--no-tags','--no-recurse-submodules',
        '--no-auto-maintenance','origin','refs/heads/main:refs/remotes/origin/main'))
}

function Sync-BeMain {
    $ErrorActionPreference = 'Stop'
    $clock = [Diagnostics.Stopwatch]::StartNew()
    if ($env:GIT_DIR -or $env:GIT_WORK_TREE -or $env:GIT_INDEX_FILE -or $env:GIT_COMMON_DIR) {
        throw 'Remove Git directory overrides before syncing'
    }
    $git = Get-BeSyncGit
    $local = (Invoke-BeSyncTool $git @('rev-parse','--show-toplevel','--abbrev-ref','HEAD')) -split '\r?\n'
    if ($local.Count -ne 2 -or [IO.Path]::GetFullPath($local[0]) -ne $PWD.Path -or $local[1] -cne 'main') {
        throw 'Sync requires main at the BlackEngine repository root'
    }
    Assert-BeMainOrigin $git
    Update-BeSyncTracking $git
    $ids = (Invoke-BeSyncTool $git @('rev-parse','HEAD','refs/remotes/origin/main')) -split '\r?\n'
    $head,$remote = $ids
    $status = 'current'
    $ahead = $advanced = 0
    if ($head -cne $remote) {
        $counts = (Invoke-BeSyncTool $git @('rev-list','--left-right','--count',"$head...$remote")) -split '\s+'
        $ahead,$behind = [int]$counts[0],[int]$counts[1]
        if ($ahead -and $behind) { throw 'Local main diverged from origin/main' }
        if ($ahead) { $status = 'ahead' }
        if ($behind) {
            if (Invoke-BeSyncTool $git @('status','--porcelain','--untracked-files=normal','--ignore-submodules=none')) {
                throw 'Local edits prevent fast-forward. Preserve them before syncing'
            }
            if ((Invoke-BeSyncTool $git @('symbolic-ref','HEAD')) -cne 'refs/heads/main') {
                throw 'Local branch changed while syncing'
            }
            [void](Invoke-BeSyncTool $git @('merge','--ff-only','--no-autostash','--no-overwrite-ignore','--no-edit',$remote))
            $head = Invoke-BeSyncTool $git @('rev-parse','HEAD')
            if ($head -cne $remote) { throw 'Fast-forward verification failed' }
            $advanced = $behind
            $status = 'advanced'
        }
    }
    [ordered]@{ok=$true; status=$status; branch='main'; head=$head; remote=$remote
        ahead=$ahead; advanced=$advanced; ms=$clock.ElapsedMilliseconds} | ConvertTo-Json -Compress
}

if ($MyInvocation.InvocationName -ne '.') {
    Push-Location -LiteralPath (Split-Path $PSScriptRoot -Parent)
    try { Sync-BeMain } finally { Pop-Location }
}
