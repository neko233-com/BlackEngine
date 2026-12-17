# Dot-sourced by probe.ps1 only for embedded behavior tables. The same probe
# runs before packaging and from the MSI install, using two clean processes.
. "$PSScriptRoot/actor-harness.ps1"
$layerKey=[Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
$feed="$profileRoot/feed"
$params=@{PublicKey="$profileRoot/key.der";Cache=$cache;Bucket=0}
$active="$cache/active.bepack"
$accepted="$cache/bundle/accepted.be4"
try {
    [IO.File]::WriteAllBytes($params.PublicKey,$layerKey.ExportSubjectPublicKeyInfo())
    & "$PSScriptRoot/../publish-bundle.ps1" -Graph "$PSScriptRoot/../../assets/behavior.graph.json" -OutDir $feed -Version 1 -Signer $layerKey -CookCache "$profileRoot/cook"
    $main=Get-Content -Raw -Path "$feed/*.becat"
    $night=$main.Replace('BPK2:10000:main','BPK2:10000:night')
    if ($night -ceq $main) { throw 'Missing behavior groups' }
    & $bundleUpdater @params -SourceDir $feed
    Start-Probe
    $first=Read-Actor 'behavior-main' 10 0 0 0
    $null=Read-Actor 'behavior-focus' 10 0 0 65
    if ((Read-Actor 'behavior-carry' 10 0 0 -Ns 16000000) -ne $first) { throw 'Advanced a partial tick' }
    $spun=Read-Actor 'behavior-tick' 10 15 15 -Ns 234000000
    $before=Frame-Words
    $reacted=Read-Actor 'behavior-primary' 20 0 15 83
    $moving=Frame-Words
    if ((Read-Actor 'behavior-age' 20 30 15 -Ns 500000000) -ne $reacted) { throw 'Stopped pose drifted' }
    Set-TestCatalog 2 $night
    $upgrade=& $bundleUpdater @params -SourceDir $feed
    $upgrade
    if ($upgrade -notmatch 'version=2 fetched=1 reused=3') { throw 'Only the scene should change' }
    $rebound=Read-Actor 'behavior-night' 20 30 15
    $after=Frame-Words
    $pushed=$retinted=0
    for ($i=0;$i -lt $before.Count;++$i) {
        if ($before[$i] -ne $moving[$i]) { ++$pushed }
        if ($moving[$i] -ne $after[$i]) { ++$retinted }
    }
    $peak=(179-70)*320+183
    $hero=(179-60)*320+128
    $top=(179-35)*320+128
    $green=[Drawing.Color]::FromArgb($moving[$hero])
    $purple=[Drawing.Color]::FromArgb($after[$hero])
    if ($spun -eq $first -or $pushed -lt 200 -or $retinted -lt 200 -or
        $green.G -le $green.R -or $green.G -le $green.B -or $purple.B -le $purple.G -or $purple.R -le $purple.G -or
        $moving[$top] -ne $moving[0] -or $after[$top] -eq $after[0] -or
        $before[$peak] -ne $moving[$peak] -or $moving[$peak] -ne $after[$peak]) { throw 'Expected spin-only lift and color change' }

    $pack=[IO.File]::ReadAllBytes($active)
    $meshLength=[BitConverter]::ToInt32($pack,8)
    $model=[byte[]]::new($meshLength)
    [Buffer]::BlockCopy($pack,24,$model,0,$meshLength)
    $signed=(Get-FileHash $accepted).Hash
    $derived=(Get-FileHash $active).Hash
    $badRows=[ordered]@{
        key=@{22=0}; initial=@{23=31}; target=@{25=99}; duplicate=@{32=10}; order=@{32=8}
        nonfinite=@{29=[single]::NaN}; fraction=@{33=10.5}; padding=@{119=1}; hole=@{32=0}
        deadline=@{43=0}; next=@{44=0}; duration=@{43=65536}; speed=@{29=31}
        rgb=@{38=-2}; lift=@{39=-10001}; nogeometry=@{}
    }
    foreach ($case in $badRows.Keys) {
        $data=Edit-Actor $badRows[$case]
        if ($case -eq 'nogeometry') { $data=[byte[]]$data[0..479] }
        Set-Actor 3 $data
        $rejected=$false
        try { & $bundleUpdater @params -SourceDir $feed }
        catch { if ($_.Exception.Message -notmatch 'behavior') { throw }; $rejected=$true }
        if (!$rejected -or (Get-FileHash $accepted).Hash -ne $signed -or (Get-FileHash $active).Hash -ne $derived) {
            throw "Invalid signed actor accepted: $case"
        }
        Write-LocalActor $data
        if ((Read-Actor "behavior-reject-$case" 20 30 15) -ne $rebound) { throw "Damaged behavior changed image: $case" }
        $null=& $bundleUpdater @params -Offline
        if ((Get-FileHash $active).Hash -ne $derived) { throw 'Offline repair failed' }
    }
    $secondary=Read-Actor 'behavior-secondary' 30 0 15 82
    if ($secondary -eq $rebound) { throw 'Right click failed to change frame' }
    $null=Read-Actor 'behavior-blur' 30 0 15 70
    if ((Read-Actor 'behavior-hidden' 30 0 15 -Ns 3000000000) -ne $secondary -or
        (Read-Actor 'behavior-unfocused-click' 30 0 15 76) -ne $secondary) { throw 'Background advanced' }
    Stop-Actor 2
    if ($playerLog -notmatch 'BE5 play cue=1 gain=0' -or $playerLog -notmatch 'BE5 play cue=2 gain=0') {
        throw 'Expected both device actions while behavior ran'
    }

    & $bundleUpdater @params -Offline
    Start-Probe
    $cold=Read-Actor 'behavior-cold' 30 0 0 0
    $null=Read-Actor 'behavior-refocus' 30 0 0 65
    $null=Read-Actor 'behavior-before-timeout' 30 119 3 -Ns 1983333334
    if ((Read-Actor 'behavior-timeout' 10 0 0 -Ns 16666666) -ne $first) { throw 'Exact expiry differed from reference' }
    if ((Read-Actor 'behavior-key2' 30 0 0 50) -ne $cold) { throw 'Secondary key differs from initial 30' }
    $null=Read-Actor 'behavior-clamped' 10 120 120 -Ns 5000000000
    $null=Read-Actor 'behavior-left' 20 0 120 76
    $null=Read-Actor 'behavior-wait' 20 30 120 -Ns 500000000

    # Shorten the active deadline below current age and make all three
    # rows expire on every tick. Timeout is deferred until the next tick.
    $cycle=Edit-Actor @{27=1;28=20;35=1;36=30;43=1}
    Set-Actor 3 $cycle
    & $bundleUpdater @params -SourceDir $feed
    $null=Read-Actor 'behavior-shorten' 20 30 120
    $batched=Read-Actor 'behavior-three-ticks' 20 0 118 -Ns 50000000
    $null=Read-Actor 'behavior-single-1' 30 0 118 -Ns 16666667
    $null=Read-Actor 'behavior-single-2' 10 0 115 -Ns 16666667
    $null=Read-Actor 'behavior-single-3' 20 0 116 -Ns 16666666
    Set-Actor 4 (Edit-Actor @{22=28})
    & $bundleUpdater @params -SourceDir $feed
    if ((Read-Actor 'behavior-new-key' 30 0 0 -Machine 28) -ne $cold) { throw 'New key failed to reset' }
    $null=Read-Actor 'behavior-advance-28' 30 3 351 -Ns 50000000 -Machine 28
    Set-Actor 5 (Edit-Actor @{22=28;23=10;26=31;34=31;40=31})
    & $bundleUpdater @params -SourceDir $feed
    if ((Read-Actor 'behavior-missing-id' 10 0 0 -Machine 28) -ne $first) { throw 'Missing state failed to reset' }
    # Reset the same cycle twice: 120 frames at one tick each vs one frame
    # with a 120-tick advance. Compare both final cursor and WGL backbuffer.
    foreach ($version in 6,7) {
        [BitConverter]::GetBytes([single]$version).CopyTo($cycle,22*4)
        Set-Actor $version $cycle
        & $bundleUpdater @params -SourceDir $feed
        $null=Read-Actor "behavior-cycle-$version" 30 0 0 -Machine $version
        if ($version -eq 6) {
            $stepHash=Read-Actor 'behavior-ticks-120' 30 0 280 66 -Machine 6
        } elseif ((Read-Actor 'behavior-batch-120' 30 0 280 -Ns 2000000000 -Machine 7) -ne $stepHash) {
            throw 'One 120-tick batch differs from 120 individual frames'
        }
    }

    # Fill all rows, including a maximal key and initial ID. A missing
    # primary target is a no-op; secondary self-transition resets only age.
    $boundary=Edit-Actor @{22=65535;23=65535}
    [Array]::Clear($boundary,24*4,96*4)
    for ($row=0;$row -lt 11;++$row) { [BitConverter]::GetBytes([single]($row+1)).CopyTo($boundary,(24+8*$row)*4) }
    [single[]]$lastRow=@(65535,0,65535,0,0,-30,16777215,0)
    [Buffer]::BlockCopy($lastRow,0,$boundary,112*4,32)
    Set-Actor 8 $boundary
    & $bundleUpdater @params -SourceDir $feed
    $null=Read-Actor 'behavior-last-row' 65535 0 0 -Machine 65535
    $null=Read-Actor 'behavior-max-id' 65535 3 270 -Ns 50000000 -Machine 65535
    $null=Read-Actor 'behavior-no-target' 65535 3 270 83 -Machine 65535
    $null=Read-Actor 'behavior-self' 65535 0 270 50 -Machine 65535
    Stop-Actor 7
    [ordered]@{
        embeddedMatchesMain=($base -eq $first); primaryPixels=$pushed; reboundPixels=$retinted
        primary=$reacted; night=$rebound; cold=$cold; cycle=$batched; sameAfter120=$stepHash
        signedRejected=$badRows.Count; localRejected=$badRows.Count; readbacks=$metrics.Count
    } | ConvertTo-Json | Set-Content "$dir/behavior.json"
    "$rendererName behavior: primary=$pushed rebound=$retinted signedRejected=$($badRows.Count) localRejected=$($badRows.Count)"
} finally { $layerKey.Dispose() }
