# Model fixture only. Exercise the real MSI updater and WGL context, then
# independently feed a structurally intact but semantically bad BEP2.
. "$PSScriptRoot/actor-harness.ps1"
$layerKey=[Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
$feed="$profileRoot/feed"
$params=@{PublicKey="$profileRoot/key.der";Cache=$cache;Bucket=0}
$active="$cache/active.bepack"
$accepted="$cache/bundle/accepted.be4"
function Changed-Pixels([int[]]$Previous) {
    $current=Frame-Words
    $count=0
    for ($i=0;$i -lt $current.Length;++$i) {
        if ($Previous[$i] -ne $current[$i]) { ++$count }
    }
    return $count
}
try {
    [IO.File]::WriteAllBytes($params.PublicKey,$layerKey.ExportSubjectPublicKeyInfo())
    & "$PSScriptRoot/../publish-bundle.ps1" -Graph "$PSScriptRoot/../../assets/models.graph.json" -OutDir $feed -Version 1 -Signer $layerKey -CookCache "$profileRoot/cook"
    $main=Get-Content -Raw -Path "$feed/*.becat"
    $night=$main.Replace('BPK2:10000:main','BPK2:10000:night')
    if ($night -ceq $main) { throw 'Missing model groups' }
    Start-Probe
    if ((Read-Actor 'model-start' 10 0 0 0 -Triangles $baseTriangles) -ne $base) { throw 'Offline model readback changed' }
    $first=Frame-Words
    $null=Read-Actor 'model-focus' 10 0 0 65 -Triangles $baseTriangles
    $null=Read-Actor 'model-tick' 10 15 15 -Ns 250000000 -Triangles $baseTriangles
    $motion=Changed-Pixels $first
    $spun=Frame-Words
    $pose=Read-Actor 'model-primary' 20 0 15 83 -Triangles $baseTriangles
    $pushed=Changed-Pixels $spun
    $before=Frame-Words
    if ($motion -lt 100 -or $pushed -lt 100 -or
        (Read-Actor 'model-age' 20 30 15 -Ns 500000000 -Triangles $baseTriangles) -ne $pose) {
        throw 'Missing model motion, primary action or paused pose'
    }
    & $bundleUpdater @params -SourceDir $feed
    if ((Read-Actor 'model-main' 20 30 15 -Triangles $baseTriangles) -ne $pose) {
        throw 'Signed model differs from embedded GPU scene at equal pose'
    }
    Set-TestCatalog 2 $night
    $upgrade=& $bundleUpdater @params -SourceDir $feed
    $upgrade
    $pack=[IO.File]::ReadAllBytes($active)
    $meshLength=[BitConverter]::ToInt32($pack,8)
    $model=[byte[]]::new($meshLength)
    [Buffer]::BlockCopy($pack,24,$model,0,$meshLength)
    $nightTriangles=($meshLength-480)/132
    $chunks=[Math]::Ceiling($meshLength/262144)
    if ($upgrade -notmatch "version=2 fetched=$chunks reused=3 bytes=$meshLength\b" -or $nightTriangles -eq $baseTriangles) {
        throw 'Expected only the model chunks to change, with a different triangle count'
    }
    $rebound=Read-Actor 'model-night' 20 30 15 -Triangles $nightTriangles
    $swapped=Changed-Pixels $before
    if ($swapped -lt 100) { throw 'Model swap was not visible' }
    $signed=(Get-FileHash $accepted).Hash
    $derived=(Get-FileHash $active).Hash
    # Last vertex is beyond the behavior table and preceding primitives.
    $words=[int]($meshLength/4)
    $faults=[ordered]@{
        position=@{($words-11)=[single]::NaN}
        normal=@{($words-8)=[single]::PositiveInfinity}
        rgb=@{($words-5)=0.5}
        mixed=@{($words-1)=515}
        depth=@{($words-1)=515;($words-12)=515;($words-23)=515}
        target=@{25=99}
    }
    foreach ($case in $faults.Keys) {
        $data=Edit-Actor $faults[$case]
        Set-Actor 3 $data
        $rejected=$false
        try { & $bundleUpdater @params -SourceDir $feed }
        catch {
            if ($_.Exception.Message -notmatch 'Invalid float|Invalid RGB|Mixed material|Missing texture layer|Missing behavior target') { throw }
            $rejected=$true
        }
        if (!$rejected -or (Get-FileHash $accepted).Hash -ne $signed -or (Get-FileHash $active).Hash -ne $derived) {
            throw "Malformed signed model accepted: $case"
        }
    }
    foreach ($case in $faults.Keys) {
        Write-LocalActor (Edit-Actor $faults[$case])
        if ((Read-Actor "model-reject-$case" 20 30 15 -Triangles $nightTriangles) -ne $rebound) {
            throw "Malformed local model changed GPU state: $case"
        }
    }
    if ((Read-Actor 'model-secondary' 30 0 15 82 -Triangles $nightTriangles) -eq $rebound) {
        throw 'Secondary action failed after rejected upgrades'
    }
    Stop-Actor 2
    if ($playerLog -notmatch 'BE5 play cue=1 gain=0' -or $playerLog -notmatch 'BE5 play cue=2 gain=0') {
        throw 'Expected device audio with both model actions'
    }
    & $bundleUpdater @params -Offline
    if ((Get-FileHash $active).Hash -ne $derived) { throw 'Failed offline model repair' }
    Start-Probe
    $cold=Read-Actor 'model-offline' 30 0 0 0 -Triangles $nightTriangles
    $null=Read-Actor 'model-refocus' 30 0 0 65 -Triangles $nightTriangles
    $null=Read-Actor 'model-deadline' 10 0 0 -Ns 2000000000 -Triangles $nightTriangles
    # Use main's exact uniforms and behavior with night's vertex stream.
    # Different pixels must be attributable to the changed geometry, not
    # an alternate camera, light, lift, state color, texture or graph tint.
    $control=$model.Clone()
    [Buffer]::BlockCopy($sceneBytes,0,$control,0,480)
    Set-Actor 3 $control
    & $bundleUpdater @params -SourceDir $feed
    $geometry=Read-Actor 'model-geometry' 10 0 0 -Triangles $nightTriangles
    $distinct=Changed-Pixels $first
    $other=Frame-Words
    $sky=$first[-1]
    $edges=0
    for ($i=0;$i -lt $first.Length;++$i) {
        if (($first[$i] -eq $sky) -xor ($other[$i] -eq $sky)) { ++$edges }
    }
    if ($distinct -lt 100 -or $edges -lt 100) { throw 'Model geometry did not change the silhouette' }
    Remove-Item -LiteralPath $active
    if ((Read-Actor 'model-restore' 10 0 0 -Triangles $baseTriangles) -ne $base) { throw 'BE2 303 restoration failed' }
    Stop-Actor 2
    [ordered]@{
        resource=303; sha256=$sceneDigest; bytes=$sceneBytes.Length; mainTriangles=$baseTriangles; nightTriangles=$nightTriangles
        motionPixels=$motion; primaryPixels=$pushed; swapPixels=$swapped; vertexStreamPixels=$distinct; silhouettePixels=$edges
        first=$base; pose=$pose; night=$rebound; cold=$cold; geometry=$geometry
        signedRejected=$faults.Count; localRejected=$faults.Count; readbacks=$metrics.Count
    } | ConvertTo-Json | Set-Content -LiteralPath "$dir/models.json"
    "$rendererName models: main=$baseTriangles night=$nightTriangles motion=$motion primary=$pushed swap=$swapped geometryOnly=$distinct signedRejected=$($faults.Count) localRejected=$($faults.Count)"
} finally { $layerKey.Dispose() }
