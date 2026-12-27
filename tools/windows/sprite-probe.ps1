# Exercise the same project, HWND, array texture and instance draw shipped
# in the EXE. Validate twice: installed updaters must reject incompatible
# signed atlases, and the renderer must survive a foreign cache writer.
function Test-SpriteRejection([scriptblock]$Action,[string]$Record,[string]$Live) {
    $old=(Get-FileHash -LiteralPath $Record).Hash
    $hash=(Get-FileHash -LiteralPath $Live).Hash
    $denied=$false
    try { & $Action }
    catch {
        if ($_.Exception.Message -notmatch 'Sprites require a 512x512 BTX1 atlas') { throw }
        $denied=$true
    }
    if (!$denied -or (Get-FileHash -LiteralPath $Record).Hash -ne $old -or (Get-FileHash -LiteralPath $Live).Hash -ne $hash) {
        throw "Updater failed to protect the last compatible atlas: $Live"
    }
}
function Test-SpriteReference {
    if (!$Project -or $textureDigest -ne 'D92011563857241073F96DE886885AD5E81BF40EB83DF12FAFE0EA4A1FB243D0' -or
        (Get-Content -LiteralPath "$Project/game.settings.json" -Raw | ConvertFrom-Json).speed -ne 1) { return $false }
    $texts=@{
        'src/main.wang'='C5CE7A6ACDDE818C299C2E887320CDC873B7319F5EFF6EC72AD165F9876EEE75'
        'src/Rules.wang'='069C365367F707149195F1E57AC7E278DB8937F43D30D109AE6CFBAFC6327109'
        'src/gameplay.wang'='C66F4038CA011E4C85331F7C7A2631F8F7FB38DEC8A9104C5A695DAB233B640C'
        'assets/game.graph.json'='AA2DF86666F08C0780C6603DDB7B9DF7A3BB6B8F67E883CE25C5AB42157BE81E'
    }
    foreach ($file in $texts.Keys) {
        if (!(Test-Path -LiteralPath "$Project/$file" -PathType Leaf)) { return $false }
        $text=[IO.File]::ReadAllText((Get-Item -LiteralPath "$Project/$file").FullName).Replace([string][char]13,'')
        if ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($text))) -ne $texts[$file]) { return $false }
    }
    $dusk="$Project/assets/sprites-night.png"
    return (Test-Path -LiteralPath $dusk -PathType Leaf) -and
        (Get-FileHash -LiteralPath $dusk).Hash -eq 'E28326E8925A151282A5161B2686BD6FE12FA2D6ECA6B7E38CAF4DD91964E8E5'
}
function Stop-Sprites([int]$Begin,[int]$Commits) {
    Stop-Probe 1 $Commits | Tee-Object -FilePath "$dir/renderer.txt" -Append
    Get-GameTrace $Begin
    $batches=[regex]::Matches($playerLog,"(?m)^SPRITES count=(\d+) width=$frameWidth height=$frameHeight\r?$")
    if ($batches.Count -ne $metrics.Count-$Begin -or $playerLog -notmatch '(?m)^BE2 uploads=0\r?$') {
        throw 'Missing native sprite draw or unexpected 3D upload'
    }
    for ($i=0;$i -lt $batches.Count;++$i) {
        $count=[int]$batches[$i].Groups[1].Value
        if ($count -lt 1 -or $count -gt 1024) { throw "Invalid instance count: $count" }
        $metrics[$i+$Begin].sprites=$count
    }
}
$strict=Test-SpriteReference
"$rendererName sprite probe reference=$strict"
$layerKey=[Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
$feed="$profileRoot/feed"
$params=@{PublicKey="$profileRoot/key.der";Cache=$cache;Bucket=0}
$active="$cache/active.bepack"
try {
    [IO.File]::WriteAllBytes($params.PublicKey,$layerKey.ExportSubjectPublicKeyInfo())
    $begin=$metrics.Count
    Start-Probe
    if ((Read-Frame 'sprites-start' 0) -ne $base) { throw 'Sprite initial frame is not reproducible' }
    $null=Read-Frame 'sprites-focus' 65
    $moved=Move-Right 'sprites-move'
    $null=Read-Frame 'sprites-blur' 70
    Tap-Key 'sprites-background-reset' 82
    if ((Read-Frame 'sprites-paused' -ElapsedNs 4000000000) -ne $moved) { throw 'Background advanced sprite gameplay' }
    $null=Read-Frame 'sprites-resume' 65
    $small=[byte[]]@(66,84,88,49,1,0,0,0,1,0,0,0,255,255,255,255)
    $layers=[byte[]]::new(12+512*512*8)
    ([byte[]]@(66,84,88,50,0,2,0,2,2,0,0,0)).CopyTo($layers,0)
    $invalid=[ordered]@{ size=$small; layers=$layers }
    $loose=@{Cache="$profileRoot/loose";PublicKey=$params.PublicKey;Texture=$true}
    $wireAtlas=if($ProbeAtlas){$ProbeAtlas}else{$BaseTexture}
    & "$PSScriptRoot/../publish-player.ps1" -ApplicationId $layout.Id -Signer $layerKey -OutDir "$profileRoot/day" -Version 1 -Texture $wireAtlas
    & $updater @loose -SourceDir "$profileRoot/day"
    foreach ($case in $invalid.Keys) {
        [IO.File]::WriteAllBytes("$profileRoot/$case.betex",$invalid[$case])
        & "$PSScriptRoot/../publish-player.ps1" -ApplicationId $layout.Id -Signer $layerKey -OutDir "$profileRoot/$case" -Version 2 -Texture "$profileRoot/$case.betex"
        Test-SpriteRejection { & $updater @loose -SourceDir "$profileRoot/$case" } "$profileRoot/loose/accepted.be3" "$profileRoot/loose/active.betex"
        [IO.File]::WriteAllBytes($texture,$invalid[$case])
        if ((Read-Frame "sprites-reject-$case") -ne $moved) { throw "Invalid loose atlas committed: $case" }
    }
    Remove-Item -LiteralPath $texture
    if (!$strict) {
        # Project edits can replace the entire game, including the HUD,
        # bindings, state, available asset groups and progression.
        & "$PSScriptRoot/../publish-bundle.ps1" -ApplicationId $layout.Id -Signer $layerKey -Version 1 -Rgb FFFFFF -Texture $wireAtlas -Mesh $BaseScene -OutDir $feed
        & $bundleUpdater @params -SourceDir $feed
        $null=Read-Frame 'sprites-update'
        Remove-Item -LiteralPath $active
        if ((Read-Frame 'sprites-restore') -ne $moved) { throw 'Sprite pose lost across reload' }
        Stop-Sprites $begin 1
        [ordered]@{ reference=$false; sprites=$true; start=$states.base; moved=$states['sprites-move']; readbacks=$metrics.Count } |
            ConvertTo-Json -Depth 3 | Set-Content "$dir/game.json"
        return
    }
    if ($moved -eq $base) { throw 'Sprite player did not move' }
    & "$PSScriptRoot/../publish-bundle.ps1" -Project $Project -OutDir $feed -Version 1 -Signer $layerKey -CookCache "$profileRoot/cook"
    $main=Get-Content -Raw -Path "$feed/*.becat"
    $night=$main -creplace '\A(BPK[34]:10000):main:1(?=:|\n)','$1:night:1'
    if ($main -ceq $night) { throw 'Missing sprite night group' }
    & $bundleUpdater @params -SourceDir $feed
    if ((Read-Frame 'sprites-main') -ne $moved) { throw 'Signed main lost the sprite pose' }
    Set-TestCatalog 2 $night
    & $bundleUpdater @params -SourceDir $feed
    $changed=Read-Frame 'sprites-night'
    if ($changed -eq $moved) { throw 'Night atlas did not change GPU output' }
    $version=2
    foreach ($case in $invalid.Keys) {
        $leaf=Test-Leaf dusk 3 $invalid[$case]
        Set-TestCatalog (++$version) ($night -creplace '(?m)^A:dusk:BE3:.*$',$leaf)
        Test-SpriteRejection { & $bundleUpdater @params -SourceDir $feed } "$cache/bundle/accepted.be4" $active
        # Simulate a non-profiled writer in this isolated profile only.
        & $bundleUpdater @params -SourceDir $feed -Sprites:$false
        if ((Read-Frame "sprites-bad-signed-$case") -ne $changed) { throw "Signed incompatible atlas committed: $case" }
    }
    Set-TestCatalog (++$version) $night
    & $bundleUpdater @params -SourceDir $feed
    if ((Read-Frame 'sprites-repaired') -ne $changed) { throw 'Repair lost the night pose' }
    Tap-Key 'sprites-reset-key' 82
    $reset=Read-Frame 'sprites-reset' -ElapsedNs 16666667
    $battle=Read-Frame 'sprites-battle' 66
    $null=Read-Frame 'sprites-run1' 85
    $null=Read-Frame 'sprites-run2' 85
    $upgrade=Read-Frame 'sprites-upgrade' 85
    if ($battle -eq $reset -or $upgrade -eq $battle -or (Read-Frame 'sprites-wait' 66) -ne $upgrade) { throw 'Upgrade did not pause gameplay' }
    Tap-Key 'sprites-pick' 49
    if ((Read-Frame 'sprites-choice' -ElapsedNs 16666667) -eq $upgrade) { throw 'Upgrade card input had no effect' }
    $null=Read-Frame 'sprites-next' -ElapsedNs 16666667
    $null=Read-Frame 'sprites-drag' 74
    $null=Read-Frame 'sprites-left' -ElapsedNs 16666667
    $null=Read-Frame 'sprites-home' 72
    if ((Read-Frame 'sprites-return' -ElapsedNs 16666667) -ne $reset) { throw 'Sprite restart icon failed' }
    Stop-Sprites $begin 3
    $move=$states['sprites-move']
    $restart=$states['sprites-reset']
    $card=$states['sprites-upgrade']
    $choice=$states['sprites-choice']
    if ($states.base.x -ne 64 -or $move.tick -ne 24 -or [Math]::Abs($move.x-82.4) -gt 0.001 -or
        $states['sprites-paused'].ticks -ne 0 -or $restart.tick -ne 0 -or $restart.x -ne 64 -or
        $states['sprites-battle'].tick -ne 120 -or $card.status -ne 1 -or $card.choices -ne 3 -or
        $card.kills -lt 1 -or $card.score -lt 1 -or $choice.buttons -ne 16 -or $choice.status -ne 0 -or
        $states['sprites-next'].tick -ne $card.tick+1 -or $states['sprites-left'].x -ge $choice.x -or
        $states['sprites-left'].buttons -ne 1 -or $states['sprites-return'].buttons -ne 128 -or
        $playerLog -notmatch 'BE5 play cue=1 gain=0') { throw 'Incorrect sprite gameplay trace' }
    foreach ($row in $metrics) {
        if ($row.tag -match '^sprites-(main|night|paused|reject-.+|bad-signed-.+|repaired)$' -and
            ($row.state.x -ne $move.x -or $row.state.tick -ne $move.tick)) { throw "Sprite pose lost: $($row.tag)" }
    }
    & $bundleUpdater @params -Offline
    $begin=$metrics.Count
    Start-Probe
    if ((Read-Frame 'sprites-offline' 0) -ne $reset) { throw 'Offline sprite cold start differs from reset' }
    Remove-Item -LiteralPath $active
    if ((Read-Frame 'sprites-restore') -ne $base) { throw 'Embedded sprite atlas did not return' }
    Stop-Sprites $begin 1
    [ordered]@{
        sprites=$true; reference=$true; width=$frameWidth; height=$frameHeight; start=$states.base; moved=$move
        night=$states['sprites-night']; restart=$restart; upgrade=$card; choice=$choice
        signedRejected=$invalid.Count; localRejected=$invalid.Count; updaterRejected=2*$invalid.Count; readbacks=$metrics.Count
    } | ConvertTo-Json -Depth 3 | Set-Content "$dir/game.json"
    "$rendererName sprites: x=$($move.x) upgrade=$($card.tick) kills=$($card.kills) score=$($card.score) reset=$($restart.tick)"
} finally { $layerKey.Dispose() }
