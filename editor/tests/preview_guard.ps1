#requires -Version 7.7
# Use the same CLI contract from a source tree or an extracted desktop install.
param([string]$Engine)
$ErrorActionPreference='Stop'
$PSNativeCommandUseErrorActionPreference=$false
$source=[IO.Path]::GetFullPath("$PSScriptRoot/../..")
if (!$Engine) { $Engine=$source }
$Engine=(Get-Item -LiteralPath $Engine).FullName
. "$source/scripts/guard.ps1"
$be="$Engine/tools/be.ps1"
$shell=(Get-Process -Id $PID).Path
function Assert-RejectedEdit([string[]]$Request,[string]$File,[int]$Code,[string]$Action='patch') {
    $sha=(Get-FileHash -LiteralPath $File).Hash
    $stamp=[IO.File]::GetLastWriteTimeUtc($File)
    $lines=@(& $shell -NoProfile -NonInteractive -File $be editor $Action $project @Request 2>&1)
    $actual=$LASTEXITCODE
    if ($actual -ne $Code -or $lines.Count -ne 1 -or !($lines[0]|ConvertFrom-Json).error -or
        (Get-FileHash -LiteralPath $File).Hash -cne $sha -or [IO.File]::GetLastWriteTimeUtc($File) -ne $stamp) {
        throw "Expected refusal with exit $Code and unchanged file, received $actual $lines"
    }
}
$run=New-BeRunCache
try {
    $project="$($run.FullName)/三维 工程"
    $null=& "$Engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $project
    $settings="$project/game.settings.json"
    $devices="$project/assets/devices.json"
    $scene="$project/assets/main.scene"
    $base=(Get-FileHash -LiteralPath $settings).Hash.ToLowerInvariant()
    $start=(Get-FileHash -LiteralPath $scene).Hash.ToLowerInvariant()
    $game=@('game','--expect',$base,'--device','phone','--orientation','portrait')
    [IO.File]::WriteAllText($devices,'{"format":"be.devices/1","devices":[{"id":"phone","width":900,"height":1600}]}')
    $p=& $be editor preview $project @game | ConvertFrom-Json
    if ($p.value.width -ne 900 -or $p.value.height -ne 1600) {throw 'Wrong initial preview'}
    [IO.File]::WriteAllText($devices,'{"format":"be.devices/1","devices":[{"id":"phone","width":1080,"height":1920}]}')
    Assert-RejectedEdit ($game+@('--expect-next',$p.nextRevision)) $settings 3
    $api=& $be editor inspect $project agent | ConvertFrom-Json
    if ($api.expectNext -cne '--expect-next') {throw 'Missing advertised preview guard'}
    $next=& $be editor preview $project @game | ConvertFrom-Json
    $saved=& $be editor patch $project @game --expect-next $next.nextRevision | ConvertFrom-Json
    if ($saved.value.width -ne 1080 -or $saved.value.height -ne 1920 -or $saved.revision -cne $next.nextRevision -or
        (Get-FileHash -LiteralPath $settings).Hash -ne $next.nextRevision) {throw 'Re-preview diverged from disk'}
    $node=([IO.File]::ReadAllText($scene)|ConvertFrom-Json -Depth 40).nodes[0].id
    $edit=@('scene','--expect',$start,'--node',[string]$node,'--name','保留位置')
    $preview=& $be editor preview $project @edit | ConvertFrom-Json
    Assert-RejectedEdit ($edit+@('--expect-next',$start)) $scene 3
    Assert-RejectedEdit ($edit+@('--expect-next',$preview.nextRevision)) $scene 2 preview
    $payload=ConvertTo-Json -InputObject @(@{id=$node;name='保留位置'}) -Compress
    $batch=@('scene','--expect',$start,'--edits',$payload)
    Assert-RejectedEdit ($batch+@('--expect-next',$start)) $scene 3
    $ok=& $be editor patch $project @batch --expect-next $preview.nextRevision | ConvertFrom-Json
    if ($ok.nextRevision -cne $preview.nextRevision -or (Get-FileHash -LiteralPath $scene).Hash -ne $preview.nextRevision) {
        throw 'Scene candidate mismatch across the single-node and batch paths'
    }
    $noop=@('scene','--expect',$ok.nextRevision,'--edits',$payload)
    Assert-RejectedEdit ($noop+@('--expect-next',$start)) $scene 3
    [ordered]@{ok=$true;headless=$true;catalogConflict=$true;retryWidth=$saved.value.width;sceneApplied=$true;rejected=5}|ConvertTo-Json -Compress
} finally { Close-BeRunCache $run }
