# Dot-sourced by probe.ps1. User content has no mandatory gesture, cue,
# material, animation or palette. Check its own metadata and cold pixels.
if ($BaseScene) {
    # The lower-level packer also accepts BE2 without any source document.
    $authored = @{}
    $depth = $baseDepth
    $count = $baseTriangles
    if ($hasTable) {
        $authored.behavior=[single[]]::new(99)
        [Buffer]::BlockCopy($sceneBytes,84,$authored.behavior,0,396)
    }
} else {
    $authored=& "$PSScriptRoot/../read-scene.ps1" -Scene $Scene
    $depth=0
    $count=0
    foreach ($node in $authored.nodes) {
        $depth=[Math]::Max($depth,[int]$node.layer)
        $count+=switch ($node.mesh) { plane { 2 } cube { 12 } pyramid { 6 } }
    }
}
if ($depth -ne $requiredDepth -or $playerLog -notmatch "(?m)^$rendererName renderer: .+") {
    throw "Authored material requirement or $rendererName submission differs from expected"
}
$machine=0
if ($authored.Contains('behavior')) {
    $machine=$authored.behavior[1]
    $initial=$authored.behavior[2]
    $row=3
    while ($authored.behavior[$row] -ne $initial) { $row+=8 }
    $pose="BE2 machine key=$machine id=$initial age=0 phase=0 rgb=$($authored.behavior[$row+6]) lift=$($authored.behavior[$row+7]) triangles=$count"
    if ($playerLog -notmatch "(?m)^$pose\r?$") { throw 'Wrong authored initial pose or vertex count' }
}
if ($playerLog -notmatch "(?m)^BE2 embedded behavior=$machine\r?$" -or $playerLog -match 'BE5 play|BE5 XAudio2') {
    throw 'Unexpected authored behavior or automatic audio'
}

# Probe the pipeline with a known signed gradient, not assumptions about
# custom nodes. BE4 works for both simple and multi-layer application builds.
$signer=[Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
$feed="$profileRoot/feed"
$active="$cache/active.bepack"
$params=@{Cache=$cache;PublicKey="$profileRoot/key.der";Bucket=0}
try {
    [IO.File]::WriteAllBytes($params.PublicKey,$signer.ExportSubjectPublicKeyInfo())
    $white="$profileRoot/white.betex"
    [IO.File]::WriteAllBytes($white,[byte[]]@(66,84,88,49,1,0,0,0,1,0,0,0,255,255,255,255))
    Write-Mesh $triangle "$profileRoot/control.bemesh"
    & "$PSScriptRoot/../publish-bundle.ps1" -Signer $signer -Version 1 -Rgb FFFFFF -Texture $white -Mesh "$profileRoot/control.bemesh" -OutDir $feed
} finally { $signer.Dispose() }

Start-Probe
if ((Read-Frame 'authored-restart' 0) -ne $base) { throw 'Authored first frame changed on restart' }
$null=Read-Frame 'authored-focus' 65
$elapsed=Read-Frame 'authored-ticks' 66
& $bundleUpdater @params -SourceDir $feed
$control=Read-Frame 'authored-control'
$corrupt=[IO.File]::ReadAllBytes($active)
$corrupt[-1]=$corrupt[-1] -bxor 1
[IO.File]::WriteAllBytes("$active.tmp",$corrupt)
[IO.File]::Move("$active.tmp",$active,$true)
if ((Read-Frame 'authored-bad-pack') -ne $control) { throw 'Corrupt BE4 replaced control scene' }
Remove-Item -LiteralPath $active
if ((Read-Frame 'authored-reset') -ne $base) { throw 'Could not restore authored initial scene' }
Stop-Probe 1 1 | Tee-Object -FilePath "$dir/renderer.txt" -Append
& $bundleUpdater @params -Offline
Start-Probe
if ((Read-Frame 'authored-offline' 0) -ne $control) { throw 'Offline signed control scene differs' }
Stop-Probe 1 1 | Tee-Object -FilePath "$dir/renderer.txt" -Append
[ordered]@{
    nodes=$(if (!$BaseScene) { $authored.nodes.Count }); expectedTriangles=$count; requiredDepth=$depth; behaviorKey=$machine
    visiblePixels=$metrics[0].visiblePixels; changedAfter120=($elapsed -ne $base)
    first=$base; control=$control; readbacks=$metrics.Count
} | ConvertTo-Json | Set-Content "$dir/authored.json"
