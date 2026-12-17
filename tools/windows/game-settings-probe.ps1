# The two reference games have known 1x controls. Reuse the real project's
# signed graph data; start a fresh release series in a separate profile.
# All input is dispatched to the probe's hidden HWND, never to the desktop.
function Stop-Tuning([int]$Start,[int]$Committed,[int]$Reused) {
    Stop-Probe 1 $Committed | Tee-Object -FilePath "$dir/renderer.txt" -Append
    Get-GameTrace $Start
    $uploads=if ($Sprites) { 0 } else { 1+$Committed-$Reused }
    if ([regex]::Matches($playerLog,'BE4 reused speed=').Count -ne $Reused -or
        $playerLog -notmatch "(?m)^BE2 uploads=$uploads\r?$") { throw 'Unexpected resource reload during settings update' }
}
function Check-Tick([string]$Tag,[int]$Steps) {
    $s=$states[$Tag]
    $x=if ($Sprites) { 64+$Steps*46/60.0 } else { $Steps*0.08 }
    if (!$s -or [Math]::Abs($s.x-$x) -gt 0.001 -or ($Sprites -and $s.tick -ne $Steps)) {
        throw "Gameplay did not advance as expected: $Tag x=$($s.x), expected $x at step $Steps"
    }
}
function Assert-StillCurrent {
    if ((Get-FileHash -LiteralPath $accepted).Hash -ne $floor -or (Get-FileHash -LiteralPath $active).Hash -ne $digest) {
        throw 'Rejected setting displaced the last signed pack'
    }
}
function Reject-Header([int]$Version,[string]$Text,[string]$ErrorText) {
    Set-TestCatalog $Version $Text
    $failure=$null
    try { & $bundleUpdater @params -SourceDir $feed } catch { $failure=$_.Exception.Message }
    if ($failure -cne $ErrorText) { throw "Expected $ErrorText, got $failure" }
    Assert-StillCurrent
}
function Local-Settings([byte[]]$Bytes) {
    [IO.File]::WriteAllBytes("$active.tmp",$Bytes)
    [IO.File]::Move("$active.tmp",$active,$true)
}
$beforeTune=$metrics.Count
$session="$profileRoot/settings"
$start.Environment['LOCALAPPDATA']=$session
$cache=Join-Path $session $layout.Cache
$active="$cache/active.bepack"
$accepted="$cache/bundle/accepted.be4"
$params=@{Cache=$cache;PublicKey="$profileRoot/tuning.der";Bucket=0}
$layerKey=[Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
try {
    [IO.File]::WriteAllBytes($params.PublicKey,$layerKey.ExportSubjectPublicKeyInfo())
    # Keep these BPK3/BPK2 compatibility checks independent of the
    # particle profile used by the preceding game integration tests.
    $main=$main -creplace '\ABPK4:10000:main:1:[^\n]+','BPK3:10000:main:1'
    $night=$night -creplace '\ABPK4:10000:night:1:[^\n]+','BPK3:10000:night:1'
    $day3=$main.Replace(':main:1',':main:3')
    $dusk2=$night.Replace(':night:1',':night:2')
    $dusk4=$night.Replace(':night:1',':night:4')
    $legacy=$night.Replace('BPK3:10000:night:1','BPK2:10000:night')
    Set-TestCatalog 1 $main
    & $bundleUpdater @params -SourceDir $feed
    $v1=[IO.File]::ReadAllBytes($active)
    if ([Text.Encoding]::ASCII.GetString($v1,0,4) -cne 'BEP3' -or $v1[23] -ne 1) { throw 'Missing speed in BEP3' }
    Start-Probe
    if ((Read-Frame 'tune-open' 0) -ne $base) { throw 'Cold project settings lost the main group' }
    $null=Read-Frame 'tune-focus' 65
    $null=Read-Frame 'tune-right' -VirtualKey 68 -Press
    $null=Read-Frame 'tune-one' -ElapsedNs 16666667
    # No intervening zero-delta poll: the first tick at activation must use
    # the new multiplier even when every resource is already resident.
    Set-TestCatalog 2 $day3
    $speedOnly=& $bundleUpdater @params -SourceDir $feed
    if ($speedOnly -notmatch 'fetched=0 .*bytes=0') { throw 'Speed-only update downloaded chunks' }
    $boost=Read-Frame 'tune-boost' -ElapsedNs 16666667
    $v2=[IO.File]::ReadAllBytes($active)
    $floor=(Get-FileHash -LiteralPath $accepted).Hash
    $digest=(Get-FileHash -LiteralPath $active).Hash
    $invalid=@('0','5','02','+2','2:1','')
    foreach ($speed in $invalid) {
        Reject-Header 3 ($night.Replace(':night:1',":night:$speed")) 'Invalid BPK3 game header'
    }
    Reject-Header 1 $dusk4 'Stale or conflicting BE4 version'
    if ((Read-Frame 'tune-rejected') -ne $boost) { throw 'Invalid catalog changed the visible frame' }
    # Truncate a required night-only chunk in the test feed, not in cache.
    $leaf=if ($Sprites) { 'dusk' } else { 'alternate' }
    $line=($night.Split([char]10) | Where-Object { $_.StartsWith("A:$leaf"+':') })
    $part=$line.Split(':')[-1].Split(',') | Where-Object { ![IO.File]::Exists("$cache/bundle/chunks/$_.bechunk") } | Select-Object -First 1
    if (!$part) { throw 'Missing independent night dependency' }
    $file="$feed/$part.bechunk"
    $chunk=[IO.File]::ReadAllBytes($file)
    try {
        [IO.File]::WriteAllBytes($file,[byte[]]@(0))
        Reject-Header 3 $dusk2 "Invalid chunk: $part"
    } finally { [IO.File]::WriteAllBytes($file,$chunk) }
    # Independently exercise local validation with valid checksums, including
    # a legacy BEP2 with nonzero padding, and an older genuine pack.
    Local-Settings $v1
    if ((Read-Frame 'tune-stale') -ne $boost) { throw 'Stale local settings displaced v2' }
    foreach ($case in 'zero','high','legacy') {
        $bytes=$v2.Clone()
        $bytes[4]=3
        $bytes[23]=switch ($case) { zero { 0 }; high { 5 }; legacy { $bytes[3]=50; 2 } }
        $sha=[Security.Cryptography.SHA256]::Create()
        try { $sha.ComputeHash($bytes,0,$bytes.Length-32).CopyTo($bytes,$bytes.Length-32) } finally { $sha.Dispose() }
        Local-Settings $bytes
        if ((Read-Frame "tune-local-$case") -ne $boost) { throw "Invalid local settings activated: $case" }
    }
    Local-Settings $v2
    $day=Read-Frame 'tune-day' -ElapsedNs 16666667
    Set-TestCatalog 3 $dusk2
    & $bundleUpdater @params -SourceDir $feed
    $changed=Read-Frame 'tune-night'
    if ($changed -eq $day) { throw 'Changing the selected group did not change GPU output' }
    $null=Read-Frame 'tune-two' -ElapsedNs 16666667
    Stop-Tuning $beforeTune 3 1
    Check-Tick 'tune-one' 1
    Check-Tick 'tune-boost' 4
    Check-Tick 'tune-day' 7
    Check-Tick 'tune-night' 7
    Check-Tick 'tune-two' 9
    # Explicit main selection wins over the night default, not over speed.
    $pinned="$session/pinned"
    & $bundleUpdater -Cache $pinned -Bucket 0 -PublicKey $params.PublicKey -SourceDir $feed -AssetGroup main
    $fixed=[IO.File]::ReadAllBytes("$pinned/active.bepack")
    if ($fixed[23] -ne 2 -or $fixed.Length -ne $v1.Length -or
        [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([IO.MemoryStream]::new($fixed,24,$fixed.Length-56))) -ne
        [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([IO.MemoryStream]::new($v1,24,$v1.Length-56)))) {
        throw 'Pinned main group did not preserve resources with new settings'
    }
    [IO.File]::Move($active,"$session/v3.bepack")
    & $bundleUpdater @params -Offline
    $begin=$metrics.Count
    Start-Probe
    if ((Read-Frame 'tune-offline' 0) -ne $reset) { throw 'Offline settings restored the wrong palette' }
    $null=Read-Frame 'tune-refocus' 65
    $null=Read-Frame 'tune-move' -VirtualKey 68 -Press
    $null=Read-Frame 'tune-cold-two' -ElapsedNs 16666667
    Set-TestCatalog 4 $legacy
    & $bundleUpdater @params -SourceDir $feed
    $null=Read-Frame 'tune-bpk2' -ElapsedNs 16666667
    Set-TestCatalog 5 $dusk4
    & $bundleUpdater @params -SourceDir $feed
    $null=Read-Frame 'tune-four' -ElapsedNs 16666667
    Remove-Item -LiteralPath $active
    $null=Read-Frame 'tune-reset' -ElapsedNs 16666667
    Stop-Tuning $begin 3 2
    Check-Tick 'tune-offline' 0
    Check-Tick 'tune-cold-two' 2
    Check-Tick 'tune-bpk2' 3
    Check-Tick 'tune-four' 7
    Check-Tick 'tune-reset' 8
    [ordered]@{
        speedOnly=$speedOnly; wrongHeaders=$invalid.Count; staleRejected=$true; badChunkRejected=$true
        invalidLocal=3; pinnedMain=$true; gpuReuses=3; readbacks=$metrics.Count-$beforeTune
        normal=$states['tune-one']; boosted=$states['tune-boost']; retained=$states['tune-day']
        night=$states['tune-night']; nightTick=$states['tune-two']; offline=$states['tune-cold-two']
        bpk2=$states['tune-bpk2']; four=$states['tune-four']; fallback=$states['tune-reset']
    } | ConvertTo-Json -Depth 4 | Set-Content "$dir/settings.json"
    "$rendererName settings: $speedOnly; invalid=$($invalid.Count); offline/BPK2/reset passed"
} finally { $layerKey.Dispose() }
