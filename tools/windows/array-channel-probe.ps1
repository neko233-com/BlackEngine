# Legacy scenes may receive a multi-layer BE3, but never a loose BE2
# referencing more than one layer. Even hand-written cache files are checked.
$profile = "$profileRoot/array-channel"
$dataDir = [IO.Directory]::CreateDirectory("$profile/BlackEngine/Player").FullName
$src = "$profile/release"
$start.Environment['LOCALAPPDATA'] = $profile
$key = [Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
try {
    $argsBE = @{ Cache=$dataDir; SourceDir=$src; PublicKey="$profile/key.der" }
    [IO.File]::WriteAllBytes($argsBE.PublicKey,$key.ExportSubjectPublicKeyInfo())
    [byte[]]$single = @(66,84,88,49,1,0,0,0,1,0,0,0,20,255,64,255)
    [byte[]]$array = @(66,84,88,50,1,0,1,0,64,0,0,0,20,255,64,255)+(@(240,0,0,255)*63)
    [IO.File]::WriteAllBytes("$profile/64.betex",$array)
    & "$PSScriptRoot/../publish-player.ps1" -Signer $key -Version 1 -OutDir $src -Texture "$profile/64.betex"
    [IO.File]::WriteAllBytes("$dataDir/active.betex",$single)
    Start-Probe
    $control = Read-Frame 'array-layer1-control' 0
    & $updater @argsBE -Texture
    if ((Read-Frame 'array-independent-64') -ne $control) { throw 'Array sampling changed layer 1' }
    $invalid = $triangle.Clone()
    foreach ($slot in 31,42,53) { $invalid[$slot]=515 }
    Write-Mesh $invalid "$profile/multi.bemesh"
    $id = (Get-FileHash "$profile/multi.bemesh").Hash.ToLowerInvariant()
    Copy-Item -LiteralPath "$profile/multi.bemesh" -Destination "$src/$id.bemesh"
    [IO.File]::WriteAllText("$src/scene.txt",(Sign-TestIndex "BE2:1:$id" $key))
    $rejected = $false
    try { & $updater @argsBE -Scene }
    catch { if ($_.Exception.Message -notmatch 'Multi-layer scene') { throw }; $rejected=$true }
    if (!$rejected -or [IO.File]::Exists("$dataDir/accepted.be2")) { throw 'Independent scene took an array dependency' }
    Write-Mesh $invalid "$dataDir/active.bemesh"
    if ((Read-Frame 'array-reject-loose') -ne $control) { throw 'Renderer accepted a loose multi-layer scene' }
    Remove-Item -LiteralPath "$dataDir/active.betex"
    if ((Read-Frame 'array-independent-reset') -ne $base) { throw 'Array reset changed embedded image' }
    # Smallest legal behavior scene: only one triangle follows the table.
    [single[]]$table = @(-16777216,9,1, 1,2,0,0,0,0,-1,0, 2,1,0,0,0,1,65535,100)+(@(0)*80)
    [single[]]$model = $triangle[0..20]+$table+$triangle[21..53]
    foreach ($slot in 130,141,152) { $model[$slot]=259 }
    Write-Mesh $model "$profile/actor.bemesh"
    $publish = "$PSScriptRoot/../publish-player.ps1"
    & $publish -Signer $key -Version 2 -OutDir $src -Mesh "$profile/actor.bemesh"
    & $updater @argsBE -Scene
    $before = Read-Frame 'loose-behavior' 65
    if ((Read-Frame 'loose-primary' 76) -eq $before) { throw 'Independent actor failed to react' }
    $acting = Read-Frame 'loose-clock' -ElapsedNs 250000000
    & $publish -Signer $key -Version 1 -OutDir $src -Rgb FF0000
    & $updater @argsBE
    & $updater @argsBE -Texture
    New-TestBank "$profile/effect.beaudio" @(2400,2400)
    & $publish -Signer $key -Version 1 -OutDir $src -Audio "$profile/effect.beaudio"
    & $updater @argsBE -Audio
    if ((Read-Frame 'loose-independent') -ne $acting) { throw 'BE1/3/5 displaced active state' }
    $model[25]=17
    Write-Mesh $model "$dataDir/active.bemesh"
    if ((Read-Frame 'loose-bad-target') -ne $acting) { throw 'Independent malformed target displaced state' }
    Stop-Probe 5 | Tee-Object -FilePath "$dir/renderer.txt" -Append
    if ([regex]::Matches($playerLog,'BE2 machine key=9 id=2 age=15 phase=15 .*triangles=1').Count -ne 3) {
        throw 'Independent channel reset the active actor'
    }
} finally {
    $key.Dispose()
    $start.Environment['LOCALAPPDATA']=$profileRoot
}
