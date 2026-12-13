#requires -Version 7.5
using namespace System.Security.Cryptography
# Exercise the actual watcher and updater. No window, installation or user cache.
param()
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$tools=(Get-Item "$PSScriptRoot/..").FullName
$session=[guid]::NewGuid()
$run=[IO.Directory]::CreateDirectory("$tools/../build/particle-settings-live/$($session.ToString('N'))").FullName
$game="$run/粒子 Live"
$id='org.example.fxwatch'
$file="$game/assets/particles.json"
$preview=[IO.Path]::GetFullPath("$tools/../build/graph-preview/$($session.ToString('N'))")
$cache="$preview/BlackEngine/Player"
$active="$cache/active.bepack"
$accepted="$cache/bundle/accepted.be4"
$head="$preview/feed/bundle.txt"
$results=[Collections.Generic.List[object]]::new()
function Save([string]$Text) {
    [IO.File]::WriteAllText("$file.tmp",$Text)
    [IO.File]::Move("$file.tmp",$file,$true)
}
function Wait-Log([string]$Pattern) {
    $timer=[Diagnostics.Stopwatch]::StartNew()
    do {
        $stopped=$worker.State -notin 'NotStarted','Running'
        if (@(Receive-Job $worker -Keep) -cmatch $Pattern) { return }
        if ($stopped) { break }
        Start-Sleep -Milliseconds 75
    } while ($timer.Elapsed.TotalSeconds -lt 60)
    throw "Live did not report $Pattern. See $run/live.log"
}
function Sum([string]$Path) { (Get-FileHash -LiteralPath $Path).Hash }
function Commit([int]$Version,[string]$Words) {
    $settings=if ($Words) { ' particles='+$Words[0]+' canvas='+$Words[2] } else { '' }
    Wait-Log "^committed=$Version elapsedMs=[0-9]+ speed=1 group=main$settings$"
    if ($Version -gt 1) { Wait-Log "^BE4 active version=$Version fetched=0 reused=[1-9][0-9]* bytes=0$" }
    $record=[IO.File]::ReadAllText($accepted).Split([char]10,4)
    $expected=if ($Words) { 'BPK4:10000:main:1:'+$Words } else { 'BPK3:10000:main:1' }
    if ($record.Length -ne 4 -or $record[0] -cne 'BPG1:' -or $record[1] -cne [IO.File]::ReadAllText($head) -or
        !$record[1].StartsWith("BE4:$Version"+':') -or $record[2] -cne $expected) { throw "Unexpected signed state v$Version" }
    $bytes=[IO.File]::ReadAllBytes($active)
    $magic=if ($Words) { 'BEP4' } else { 'BEP3' }
    if ([Text.Encoding]::ASCII.GetString($bytes,0,4) -cne $magic -or [BitConverter]::ToInt32($bytes,4) -ne $Version -or
        $bytes[23] -ne 1) { throw "Invalid active header v$Version" }
    if ($Words) {
        $values=for ($i=0;$i -lt 10;++$i) { [BitConverter]::ToInt32($bytes,24+4*$i) }
        if (($values -join ':') -cne $Words) { throw "Wrong BEP4 configuration v$Version" }
    }
    $label="v$Version"
    [IO.File]::WriteAllBytes("$run/$label.bepack",$bytes)
    [IO.File]::Copy($accepted,"$run/$label.be4")
    $results.Add([ordered]@{version=$Version; header=$expected; cache=$magic; sha256=(Sum $active)})
}
"Testing particle Live in $run"
$null=& "$tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $game -ApplicationId $id
$fx=[ordered]@{
    format='blackengine.particles/1'; enabled=$true; canvas=$false; seed=233; count=96
    life=100; interval=24; x=-1500; y=1600; z=0; rgb='FF00FF'
}
Save ($fx | ConvertTo-Json -Compress)
$worker=Start-ThreadJob -ArgumentList $tools,$game,$session,$run -ScriptBlock {
    param($tools,$game,$session,$run)
    $ErrorActionPreference='Stop'
    & "$tools/live-graph.ps1" -Project $game -Session $session -CookCache "$run/cook" -MaxCommits 5 3>&1 |
        ForEach-Object { "$_" }
}
try {
    Commit 1 '1:0:233:96:100:24:-1500:1600:0:16711935'
    $fx.canvas=$true
    $fx.x=800
    $fx.rgb='010203'
    Save ($fx | ConvertTo-Json -Compress)
    Commit 2 '1:1:233:96:100:24:800:1600:0:66051'
    $old=Sum $head
    Save '{"format":'
    Wait-Log 'Keeping last preview: Invalid assets/particles.json'
    if ((Sum $head) -cne $old -or (Sum $active) -cne $results[-1].sha256 -or
        (Sum $accepted) -cne (Sum "$run/v2.be4")) { throw 'Broken draft displaced signed v2' }
    $fx.enabled=$false
    Save ($fx | ConvertTo-Json -Compress)
    Commit 3 '0:1:233:96:100:24:800:1600:0:66051'
    [IO.File]::Delete($file)
    Commit 4 ''
    $fx.enabled=$true
    $fx.canvas=$false
    $fx.seed=171
    $fx.z=-30
    Save ($fx | ConvertTo-Json -Compress)
    Commit 5 '1:0:171:96:100:24:800:1600:-30:66051'
    $null=Wait-Job $worker -Timeout 15
    if ($worker.State -ne 'Completed') { throw 'Live did not stop at MaxCommits' }
    [IO.File]::Move($active,"$run/before-offline.bepack")
    $null=& "$tools/update-bundle.ps1" -ApplicationId $id -Particles -Cache $cache -PublicKey "$preview/public.der" -Offline
    if ((Sum $active) -cne $results[-1].sha256) { throw 'Cannot recover signed particle settings offline' }
    [ordered]@{preview=$preview; rejectedDraft=$true; offline=$true; commits=$results} |
        ConvertTo-Json -Depth 4 | Set-Content -LiteralPath "$run/result.json"
    "PASS Live v1..5: world, Canvas, rejected draft, disabled, BPK3 deletion, BPK4 recreation, offline; $run/result.json"
} finally {
    Stop-Job $worker
    Receive-Job $worker -ErrorAction Continue *> "$run/live.log"
    Remove-Job $worker
}
