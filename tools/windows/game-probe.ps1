# Win32 keyboard replay via our own HWND. Never inject system-wide input.
# Only the shipping fixture has prescribed logic; edited projects are free
# to change controls, targets, geometry, UI and simulation.
. "$PSScriptRoot/actor-harness.ps1"
function Test-ReferenceGame {
    if (!$Project -or $sceneDigest -ne '42C205ACB186228725AB184E451B988F54690A0987DB3A5184EB2AFA663C8E09' -or
        $baseBank -ne '09FFF018088CD378964256358AB79319C3956A8C799E0533788C6B3D14B48D9A' -or
        $textureDigest -ne '0F4289030E102E9059A7B8AAF9ECCE97B53A795EA1A3086DBA08F261E497BF21') { return $false }
    $projectFiles=@{
        'src/gameplay.wang'='81BE46B8FD704BD391498BF2F9ED279A65CF53A9DA69F59561799D1260F6DA40'
        'src/demo3d.wang'='E104A062A7663FD93E5935151292F82F7F1A5C35BFA52EEB61935F3B904864AC'
        'assets/game.graph.json'='90CC91B5E09078E6732E7DD2A0C0984B926A941290781E8296454A4551313A38'
        'assets/night.scene.json'='4E174C7ABB8E66D9FBCC1C7C146A491CB0B5C0639FBFF2E4E41ADA0BB2E68B5B'
    }
    foreach ($file in $projectFiles.Keys) {
        if (!(Test-Path -LiteralPath "$Project/$file" -PathType Leaf)) { return $false }
        $src=[IO.File]::ReadAllText((Get-Item -LiteralPath "$Project/$file").FullName).Replace([string][char]13,'')
        if ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($src))) -ne $projectFiles[$file]) {
            return $false
        }
    }
    $lunar="$Project/assets/models/lunar.glb"
    if (!(Test-Path -LiteralPath $lunar -PathType Leaf) -or
        (Get-FileHash -LiteralPath $lunar).Hash -ne '11C85F0A989D03C47FB555D282DAEAF6ACCA6E1036BF5FE9D588E00842427FFD') { return $false }
    return (Get-Content -LiteralPath "$Project/game.settings.json" -Raw | ConvertFrom-Json).speed -eq 1
}
function Tap-Key([string]$Tag,[int]$Key) {
    $null=Read-Frame "$Tag-down" -VirtualKey $Key -Press
    $null=Read-Frame "$Tag-up" -VirtualKey $Key
}
function Move-Right([string]$Tag) {
    $null=Read-Frame "$Tag-d" -VirtualKey 68 -Press
    $null=Read-Frame "$Tag-8" -ElapsedNs 133333334
    $null=Read-Frame "$Tag-right" -VirtualKey 39 -Press
    $null=Read-Frame "$Tag-d-up" -VirtualKey 68
    $null=Read-Frame "$Tag-16" -ElapsedNs 133333334
    $hash=Read-Frame $Tag -ElapsedNs 133333334
    $null=Read-Frame "$Tag-right-up" -VirtualKey 39
    return $hash
}
function Stop-Game([int]$Begin,[int]$Commits) {
    Stop-Probe 1 $Commits | Tee-Object -FilePath "$dir/renderer.txt" -Append
    if ($playerLog -notmatch "(?m)^BE2 uploads=$($Commits+1)\r?$") { throw 'Unexpected geometry re-upload' }
    Get-GameTrace $Begin
}
$states=@{}
Get-GameTrace 0
if ($Sprites) {
    . "$PSScriptRoot/sprite-probe.ps1"
    return
}
$strict=Test-ReferenceGame
"Project probe reference=$strict"
$layerKey=[Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
$feed="$profileRoot/feed"
$params=@{PublicKey="$profileRoot/key.der";Cache=$cache;Bucket=0}
$active="$cache/active.bepack"
$accepted="$cache/bundle/accepted.be4"
try {
    [IO.File]::WriteAllBytes($params.PublicKey,$layerKey.ExportSubjectPublicKeyInfo())
    $begin=$metrics.Count
    Start-Probe
    if ((Read-Frame 'game-restart' 0) -ne $base) { throw 'Project initial frame is not reproducible' }
    $null=Read-Frame 'game-focus' 65
    if ($strict) {
        # Matched no-pickup control: identical 25 simulation ticks including
        # player yaw, position and bob. Only the action differs.
        $walk=Move-Right 'game-control-move'
        $control=Read-Frame 'game-control' -ElapsedNs 16666667
        $untaken=Frame-Words
        Tap-Key 'game-rewind' 82
        if ((Read-Frame 'game-spawn' -ElapsedNs 16666667) -ne $base) { throw 'Restart failed before replay' }
    }
    $moved=Move-Right 'game-move'
    Tap-Key 'game-space' 32
    $collected=Read-Frame 'game-pickup' -ElapsedNs 16666667
    $taken=Frame-Words
    $null=Read-Frame 'game-w' -VirtualKey 87 -Press
    $null=Read-Frame 'game-blur' 70
    Tap-Key 'game-background-reset' 82
    if ((Read-Frame 'game-paused' -ElapsedNs 4000000000) -ne $collected) { throw 'Background advanced project gameplay' }
    $null=Read-Frame 'game-resume' 65
    if (!$strict) {
        # Independent signed control generation does not assume that a
        # custom project even has a second group, a player or any targets.
        $white="$profileRoot/white.betex"
        [IO.File]::WriteAllBytes($white,[byte[]]@(66,84,88,49,1,0,0,0,1,0,0,0,255,255,255,255))
        Write-Mesh $triangle "$profileRoot/control.bemesh"
        & "$PSScriptRoot/../publish-bundle.ps1" -ApplicationId $layout.Id -Signer $layerKey -Version 1 -Rgb FFFFFF -Texture $white -Mesh "$profileRoot/control.bemesh" -OutDir $feed
        & $bundleUpdater @params -SourceDir $feed
        $null=Read-Frame 'game-update'
        Remove-Item -LiteralPath $active
        if ((Read-Frame 'game-restore') -ne $collected) { throw 'Hot reload lost the project pose' }
        Stop-Game $begin 1
        [ordered]@{ reference=$false; start=$states.base; moved=$states['game-move']; pickup=$states['game-pickup']; readbacks=$metrics.Count } |
            ConvertTo-Json -Depth 3 | Set-Content "$dir/game.json"
        return
    }
    if ($moved -eq $base -or $moved -ne $walk) { throw 'Held inputs did not move or replay consistently' }
    $missing=0
    for ($i=0;$i -lt $taken.Length;++$i) { if ($untaken[$i] -ne $taken[$i]) { ++$missing } }
    if ($missing -lt 10 -or $control -eq $collected) { throw 'Pickup did not hide target pixels' }
    & "$PSScriptRoot/../publish-bundle.ps1" -Project $Project -OutDir $feed -Version 1 -Signer $layerKey -CookCache "$profileRoot/cook"
    $main=Get-Content -Raw -Path "$feed/*.becat"
    $night=$main -creplace '\A(BPK[34]:10000):main:1(?=:|\n)','$1:night:1'
    if ($main -ceq $night) { throw 'Missing gameplay night group' }
    & $bundleUpdater @params -SourceDir $feed
    if ((Read-Frame 'game-main') -ne $collected) { throw 'Signed main did not preserve the scene or pickup' }
    Set-TestCatalog 2 $night
    & $bundleUpdater @params -SourceDir $feed
    $changed=Read-Frame 'game-night'
    if ($changed -eq $collected) { throw 'Project night update was invisible' }
    $pack=[IO.File]::ReadAllBytes($active)
    $meshLength=[BitConverter]::ToInt32($pack,8)
    $model=[byte[]]::new($meshLength)
    $meshOffset=if ([Text.Encoding]::ASCII.GetString($pack,0,4) -ceq 'BEP4') { 64 } else { 24 }
    [Buffer]::BlockCopy($pack,$meshOffset,$model,0,$meshLength)
    $signed=(Get-FileHash $accepted).Hash
    $derived=(Get-FileHash $active).Hash
    # All three corners must agree on the entire binding, not just layer.
    $badCodes=[ordered]@{actor17=17664; alias0=1024; alias1=1025; low=1279; high=1540; fractional=1280.5; mixed=1280}
    foreach ($case in $badCodes.Keys) {
        $v=$badCodes[$case]
        $data=Edit-Actor @{31=$v;42=$v;53=$v}
        if ($case -eq 'mixed') { [BitConverter]::GetBytes([single]2304).CopyTo($data,53*4) }
        Set-Actor 3 $data
        $rejected=$false
        try { & $bundleUpdater @params -SourceDir $feed }
        catch { if ($_.Exception.Message -notmatch 'material code') { throw }; $rejected=$true }
        if (!$rejected -or (Get-FileHash $accepted).Hash -ne $signed -or (Get-FileHash $active).Hash -ne $derived) {
            throw "Signed invalid project binding accepted: $case"
        }
        Write-LocalActor $data
        if ((Read-Frame "game-reject-$case") -ne $changed) { throw "Invalid project binding reached GPU: $case" }
        [IO.File]::WriteAllBytes("$active.tmp",$pack)
        [IO.File]::Move("$active.tmp",$active,$true)
    }
    Tap-Key 'game-reset-key' 82
    $reset=Read-Frame 'game-reset' -ElapsedNs 16666667
    $rest=Frame-Words
    $null=Read-Frame 'game-e' -VirtualKey 69 -Press
    if ((Read-Frame 'game-camera' -ElapsedNs 133333334) -eq $reset) { throw 'Camera key did not affect GPU output' }
    $null=Read-Frame 'game-e-up' -VirtualKey 69
    $null=Read-Frame 'game-q' -VirtualKey 81 -Press
    $null=Read-Frame 'game-camera-return' -ElapsedNs 133333334
    $null=Read-Frame 'game-q-up' -VirtualKey 81
    Tap-Key 'game-forward' 87
    $null=Read-Frame 'game-short-tap' -ElapsedNs 133333334
    $null=Read-Frame 'game-animate' 66
    # Left crystal only. The camera has returned to zero and the player's
    # idle motion in the center cannot enter this area. Frame is bottom up.
    $spinning=Frame-Words
    $spinPixels=0
    for ($y=-18;$y -lt 45;++$y) {
        $i=($frameHeight/2-1-$y)*$frameWidth+$frameWidth/2-168
        for ($x=0;$x -lt 58;++$x) { if ($rest[$i+$x] -ne $spinning[$i+$x]) { ++$spinPixels } }
    }
    if ($spinPixels -lt 50) { throw "Left crystal failed to spin: $spinPixels" }
    Stop-Game $begin 2
    if ($playerLog -notmatch 'BE5 play cue=1 gain=0') { throw 'Missing project pickup audio action' }
    $move=$states['game-move']
    $pickup=$states['game-pickup']
    $restart=$states['game-reset']
    if ($states.base.score -ne 0 -or $states.base.x -ne 0 -or $states.base.total -ne 3 -or
        $move.x -ne 1.92 -or $move.score -ne 0 -or $move.targetYaw -eq 100 -or
        $move.phase -ne 24 -or $states['game-animate'].phase -ne 144 -or $restart.phase -ne 0 -or
        $pickup.buttons -ne 64 -or $pickup.flash -ne 1 -or $states['game-paused'].ticks -ne 0 -or
        $restart.score -ne 0 -or $restart.targetYaw -eq 100 -or $restart.x -ne 0 -or $restart.z -ne 0 -or
        $states['game-camera'].yaw -le 0 -or [Math]::Abs($states['game-camera-return'].yaw) -gt 1e-5 -or
        $states['game-short-tap'].z -ne -0.08) { throw 'Unexpected Wang project input trace' }
    foreach ($row in $metrics) {
        if ($row.tag -match '^game-(pickup|paused|main|night|reject-.+)$' -and
            ($row.state.x -ne 1.92 -or $row.state.score -ne 1 -or $row.state.targetYaw -ne 100 -or $row.state.phase -ne 25)) {
            throw "Project pickup lost: $($row.tag)"
        }
    }
    & $bundleUpdater @params -Offline
    $begin=$metrics.Count
    Start-Probe
    if ((Read-Frame 'game-offline' 0) -ne $reset) { throw 'Offline cold start differs from reset' }
    # At slot 16 material remainders 256 and 263 are valid. Verify a good
    # signed generation can still commit after all rejection paths.
    Set-Actor 3 (Edit-Actor @{31=16640;42=16640;53=16640;64=16647;75=16647;86=16647})
    & $bundleUpdater @params -SourceDir $feed
    $null=Read-Frame 'game-slot-16'
    Remove-Item -LiteralPath $active
    if ((Read-Frame 'game-restore') -ne $base) { throw 'Project embedded content was not restored' }
    Stop-Game $begin 2
    [ordered]@{
        reference=$true; width=$frameWidth; height=$frameHeight; start=$states.base; moved=$move; pickup=$pickup
        night=$states['game-night']; restart=$restart; targetPixels=$missing; spinPixels=$spinPixels; signedRejected=$badCodes.Count
        localRejected=$badCodes.Count; readbacks=$metrics.Count
    } | ConvertTo-Json -Depth 3 | Set-Content "$dir/game.json"
    "$rendererName project: move=$($move.x) pickup=$($pickup.score) hidden=$($pickup.targetYaw) pixels=$missing rejected=$($badCodes.Count) reset=$($restart.score)"
} finally { $layerKey.Dispose() }
