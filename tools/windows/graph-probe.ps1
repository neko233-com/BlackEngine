# Dot-sourced by probe.ps1. Reuse the two BPK1 image references, but give
# BPK2 its own key, feed and two player profiles. Only a graph authored
# independently of the production publisher can sign intentionally bad rows.
function Write-TestGraph([int]$Version,[string]$Text) {
    $bytes = [Text.Encoding]::UTF8.GetBytes($Text)
    $hash = [Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($bytes))
    [IO.File]::WriteAllBytes("$feed/$hash.becat",$bytes)
    $message = 'BE4:{0}:{1}' -f $Version,$hash
    $sig = $graphSigner.SignData([Text.Encoding]::ASCII.GetBytes($message),
        [Security.Cryptography.HashAlgorithmName]::SHA256,
        [Security.Cryptography.DSASignatureFormat]::IeeeP1363FixedFieldConcatenation)
    [IO.File]::WriteAllText("$feed/bundle.txt",$message+':'+[Convert]::ToBase64String($sig))
}
function Reject-Graph([scriptblock]$Action,[string]$Pattern) {
    try { & $Action }
    catch { if ($_.Exception.Message -notmatch $Pattern) { throw }; return }
    throw "Expected graph rejection: $Pattern"
}
function Check-GraphCache([string]$Path,[int]$Count,[string]$Image,[string]$Record) {
    if (@(Get-ChildItem -LiteralPath "$Path/bundle/chunks" -File).Count -ne $Count -or
        (Get-FileHash "$Path/active.bepack").Hash -cne $Image -or
        (Get-FileHash "$Path/bundle/accepted.be4").Hash -cne $Record) {
        throw 'Unselected objects downloaded, or failed update modified accepted state'
    }
}

$feed = [IO.Directory]::CreateDirectory("$profileRoot/graph").FullName
$graphKey = "$profileRoot/graph.der"
$quietProfile = "$profileRoot/quiet"
$liveProfile = "$profileRoot/live"
$quiet = @{ Bucket=0; PublicKey=$graphKey; Cache="$quietProfile/BlackEngine/Player" }
$live = @{ Bucket=0; PublicKey=$graphKey; Cache="$liveProfile/BlackEngine/Player" }
$empty = @{ Bucket=0; PublicKey=$graphKey; Cache="$profileRoot/empty" }
$lf = [char]10
$old = Get-Content -Path "$source1/*.becat"
$newer = Get-Content -Path "$source2/*.becat"
$graphRows = @(
    "A:green:$($old[1])"
    'P:shared:green'
    "A:pyramid:$($old[2])"
    'P:model:shared,pyramid'
    "A:detail:$($old[3])"
    'P:style:shared,detail'
    'P:quiet:model,style'
    "A:magenta:$($newer[1])"
    "A:cube:$($newer[2])"
    'P:partial:magenta,cube'
    "A:tile:$($newer[3])"
    "A:sound:$($newer[4])"
    'P:main:partial,tile,sound'
)
$small = 'BPK2:10000:main'+$lf+($graphRows -join $lf)
# The maximum valid node count, interleaving rows and a deep DAG with a
# diamond at each step. The metadata deliberately exceeds BPK1's limit.
$more = for ($i=0;$i -lt 512-$graphRows.Count;++$i) {
    if (!$i) { 'P:layer0:quiet' } else { 'P:layer{0}:layer{1},model' -f $i,($i-1) }
}
$branches = 0..32 | ForEach-Object { "layer$_" }
$more[-1] = 'P:wide:'+($branches[0..31] -join ',')
$graph = $small+$lf+($more -join $lf)
$graphSigner = [Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
try {
    [IO.File]::WriteAllBytes($graphKey,$graphSigner.ExportSubjectPublicKeyInfo())
    Write-TestGraph 1 $graph
    # The default and its audio are not present at the origin. An eager
    # read of any of their chunks would fail, even before we check the cache.
    Copy-Item -Path "$source1/*.bechunk" -Destination $feed
    $selected = & $bundleUpdater @quiet -SourceDir $feed -AssetGroup quiet
    $q = $quiet.Cache
    $qPack = [IO.File]::ReadAllBytes("$q/active.bepack")
    if ($selected -notmatch 'version=1 fetched=3 reused=0' -or [BitConverter]::ToUInt32($qPack,16) -ne 0) {
        throw "Unexpected dependency closure: $selected"
    }
    $qImage = (Get-FileHash "$q/active.bepack").Hash
    $qRecord = (Get-FileHash "$q/bundle/accepted.be4").Hash
    Reject-Graph { & $bundleUpdater @quiet -Offline } 'AssetGroup mismatch'
    Reject-Graph { & $bundleUpdater @quiet -SourceDir $feed -AssetGroup main } 'AssetGroup mismatch'
    foreach ($name in 'unknown','partial','green','Quiet','../quiet') {
        Reject-Graph { & $bundleUpdater @empty -SourceDir $feed -AssetGroup $name } 'Invalid'
    }
    Reject-Graph { & $bundleUpdater -SourceDir $source1 -AssetGroup quiet -PublicKey $bundleArgs.PublicKey -Cache $empty.Cache -Bucket 0 } 'requires BPK2'
    Check-GraphCache $q 3 $qImage $qRecord
    $start.Environment['LOCALAPPDATA'] = $quietProfile
    Start-Probe
    if ((Read-Frame 'graph-quiet' 0) -ne $bundleReference1) { throw 'Named graph loaded the wrong image' }
    Stop-Probe 1 1 | Tee-Object -FilePath "$dir/renderer.txt" -Append
    Remove-Item -LiteralPath "$q/active.bepack"
    $restored = pwsh -NoProfile -File $bundleUpdater -Offline -AssetGroup quiet -PublicKey $graphKey -Cache $q
    if ($LASTEXITCODE -or $restored -notmatch 'fetched=0 reused=3') { throw "Named graph offline failure: $restored" }
    Check-GraphCache $q 3 $qImage $qRecord
    Start-Probe
    if ((Read-Frame 'graph-offline' 0) -ne $bundleReference1) { throw 'Offline graph changed' }
    Stop-Probe 1 1 | Tee-Object -FilePath "$dir/renderer.txt" -Append

    # A separate profile tracks the signed default rather than a fixed ID.
    $oldDefault = $small.Replace('10000:main','10000:quiet')
    Write-TestGraph 1 $oldDefault
    Reject-Graph { & $bundleUpdater @quiet -SourceDir $feed -AssetGroup quiet } 'conflicting'
    & $bundleUpdater @live -SourceDir $feed
    $path = $live.Cache
    $image = (Get-FileHash "$path/active.bepack").Hash
    $record = (Get-FileHash "$path/bundle/accepted.be4").Hash
    $start.Environment['LOCALAPPDATA'] = $liveProfile
    Start-Probe
    if ((Read-Frame 'graph-default-v1' 0) -ne $bundleReference1) { throw 'Initial default did not match' }
    Reject-Graph { & $bundleUpdater @live -AssetGroup quiet -Offline } 'AssetGroup mismatch'
    # Reject signed malformed metadata even for unreachable nodes, before
    # fetching payloads. Include both a duplicate asset ID and a same-content
    # collision through two distinct asset IDs in an unselected closure.
    $hash = $old[1].Split(':')[2]
    $invalid = @(
        $small.Replace('10000:main','10001:main')
        $small.Replace('10000:main','01000:main')
        $small.Replace('10000:main','10000:partial')
        $small.Replace('10000:main','10000:magenta')
        $small.Replace('10000:main','10000:missing')
        $small.Replace('BPK2:','BPK2:'+[char]0)
        $small.Replace('P:style','P:stýle')
        $small.Replace('A:green','A:Green')
        $small.Replace('BE1:3:','BE1:03:')
        $small.Replace('BE3:','BE4:')
        $small.Replace($hash,$hash.ToUpperInvariant())
        $small.Replace('P:shared:green','P:shared:quiet')
        $small.Replace('P:shared:green','P:shared:shared')
        $small.Replace('P:shared:green','P:shared:green,green')
        $small.Replace('P:shared:green','P:shared:green:')
        ($small+$lf)
        ($small+$lf+'P:green:quiet')
        ($small+$lf+'P:orphan:missing')
        ($small+$lf+'P:orphan:')
        ($small+$lf+'P:'+('z'*33)+':quiet')
        ($small+$lf+($more[0..32] -join $lf)+$lf+'P:wide:'+($branches -join ','))
        ($small+$lf+'A:extra:BE3:16:'+$hash)
        ($small+$lf+"A:twin:$($old[1])"+$lf+'P:ambiguous:twin,quiet')
        ($small+$lf+'P:collision:main,quiet')
        ($graph+$lf+'P:overflow:quiet')
        ($small.PadRight(262145,'x'))
    )
    foreach ($bad in $invalid) {
        Write-TestGraph 2 $bad
        Reject-Graph { & $bundleUpdater @live -SourceDir $feed } 'Invalid|Oversized'
    }
    Check-GraphCache $path 3 $image $record
    if ((Read-Frame 'graph-rejected') -ne $bundleReference1) { throw 'Malformed graph displaced current frame' }

    Write-TestGraph 2 $graph
    Copy-Item -Path "$source2/*.bechunk" -Destination $feed
    # The earlier interruption test removed the first BE5 block. Stage it
    # from the original fixture, then damage only the final block.
    $prefix = [byte[]]::new(262144)
    [Buffer]::BlockCopy($two,0,$prefix,0,$prefix.Length)
    [IO.File]::WriteAllBytes("$feed/$first.bechunk",$prefix)
    [IO.File]::WriteAllBytes("$feed/$last.bechunk",[byte[]]::new($tail.Length))
    Reject-Graph { & $bundleUpdater @live -SourceDir $feed } 'Invalid chunk'
    Check-GraphCache $path 8 $image $record
    if ((Read-Frame 'graph-incomplete') -ne $bundleReference1) { throw 'Corrupt graph chunk displaced current frame' }
    [IO.File]::WriteAllBytes("$feed/$last.bechunk",$tail)
    $upgrade = & $bundleUpdater @live -SourceDir $feed
    if ($upgrade -notmatch 'version=2 fetched=1 reused=5 bytes=1036' -or
        @(Get-ChildItem -LiteralPath "$path/bundle/chunks" -File).Count -ne 6 -or
        (Read-Frame 'graph-default-v2') -ne $bundleReference2) { throw "Graph default upgrade failed: $upgrade" }
    Stop-Probe 1 2 | Tee-Object -FilePath "$dir/renderer.txt" -Append
    if ($playerLog -notmatch "(?s)BE4 active=1.*BE5 bank=$bank1.*BE4 active=2") { throw 'Graph did not activate BE5 atomically' }
    [ordered]@{
        updater=(Get-FileHash -LiteralPath $bundleUpdater).Hash
        rows=512; catalogBytes=$graph.Length; invalidCatalogs=$invalid.Count
        quiet=$selected; offline=$restored; upgrade=$upgrade
        quietImage=$bundleReference1; upgradedImage=$bundleReference2
    } | ConvertTo-Json | Set-Content "$dir/graph.json"
    "BPK2: $($invalid.Count) invalid catalogs rejected; quiet=$selected; offline=$restored; upgrade=$upgrade"
} finally {
    $start.Environment['LOCALAPPDATA'] = $profileRoot
    $graphSigner.Dispose()
}
