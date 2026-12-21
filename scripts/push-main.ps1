#requires -Version 7.5
# Explicit action only. Sync and development commands never invoke this file.
$ErrorActionPreference='Stop'
. "$PSScriptRoot/sync-main.ps1"
Push-Location -LiteralPath (Split-Path $PSScriptRoot -Parent)
try {
    $timer=[Diagnostics.Stopwatch]::StartNew()
    $git=Get-BeSyncGit
    if (Invoke-BeSyncTool $git @('status','--porcelain','--untracked-files=normal','--ignore-submodules=none')) {
        throw 'Commit reviewed changes before pushing main'
    }
    $sync=Sync-BeMain | ConvertFrom-Json
    if ($sync.status -eq 'ahead') {
        # Pin the reviewed local SHA and allow normal fast-forward checks on GitHub.
        [void](Invoke-BeSyncTool $git @('push','--porcelain','--no-follow-tags','--recurse-submodules=no',
            'origin',"$($sync.head):refs/heads/main"))
    }
    $meta=Get-BeSyncRemote
    if ($meta.nameWithOwner -cne 'neko233-com/BlackEngine' -or $meta.visibility -cne 'PRIVATE' -or
        $meta.defaultBranchRef.name -cne 'main') { throw 'Private main readback failed' }
    $sha=Invoke-BeSyncTool (Get-Command gh -CommandType Application | Select-Object -First 1).Source @('api','repos/neko233-com/BlackEngine/commits/main','--jq','.sha')
    if ($sha -cne $sync.head -or (Invoke-BeSyncTool $git @('rev-parse','HEAD')) -cne $sha) {
        throw 'Local and remote heads differ after push. Inspect both before retrying.'
    }
    [ordered]@{ok=$true;private=$true;branch='main';head=$sha;pushed=$sync.ahead;ms=$timer.ElapsedMilliseconds} |
        ConvertTo-Json -Compress
} finally { Pop-Location }
