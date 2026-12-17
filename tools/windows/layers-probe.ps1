# Dot-sourced by probe.ps1 for an embedded scene needing >1 sample layer.
# Signed test generations after v1 are written directly so that intentionally
# inconsistent sets can reach the installed updater independently of authoring.
. "$PSScriptRoot/test-catalog.ps1"
function Reject-LayerPair([scriptblock]$Update) {
    try { & $Update }
    catch { if ($_.Exception.Message -notmatch 'Missing texture layer') { throw }; return }
    throw 'Valid single layer was wrongly paired with a two-layer scene'
}
function Compare-Layers {
    # Draw two additional signed calibrations: all white vs black layer 2.
    # Their difference is the actual GPU coverage mask of the second layer.
    $covered = $changed = $spin = $tint = $outside = $overlap = 0
    $left=320; $right=0; $top=180; $bottom=0
    for ($i=0;$i -lt $white.Length;++$i) {
        $onSecond = $white[$i] -ne $masked[$i]
        if ($onSecond) { $covered++ }
        if ($main[$i] -ne $night[$i]) {
            $changed++
            if (!$onSecond) { $outside++ }
            $x = $i%320
            $y = 179-[int][Math]::Floor($i/320)
            $left=[Math]::Min($left,$x); $right=[Math]::Max($right,$x)
            $top=[Math]::Min($top,$y); $bottom=[Math]::Max($bottom,$y)
        }
        if ($night[$i] -ne $animated[$i]) { $spin++ }
        if ($night[$i] -ne $tinted[$i]) {
            $tint++
            if ($onSecond) { $overlap++ }
        }
    }
    $peak = (179-70)*320+183
    $cube = (179-90)*320+129
    $small = (179-115)*320+184
    if ($changed -lt 200 -or $outside -or $overlap -or $spin -lt 200 -or $tint -lt 200 -or
        $night[$peak] -eq $main[$peak] -or $night[$peak] -ne $animated[$peak] -or
        $night[$cube] -eq $tinted[$cube] -or $night[$cube] -ne $main[$cube] -or
        $night[$small] -ne $white[$small] -or $night[$small] -ne $tinted[$small]) {
        throw "Layer isolation failed: changed=$changed covered=$covered outside=$outside spin=$spin tint=$tint overlap=$overlap"
    }
    [ordered]@{
        layer2Pixels=$covered; changed=$changed; changedOutsideLayer2=$outside
        changedBounds=@($left,$top,$right,$bottom); animated=$spin; tinted=$tint; tintedOnLayer2=$overlap
        embeddedMatchesMain=($base -eq $mainHash)
        primary=$mainHash; secondary=$nightHash; layer64=$maskHash; invalidLocalPacks=$invalid.Count
    } | ConvertTo-Json | Set-Content "$dir/layers.json"
    "$rendererName layers: changed=$changed covered=$covered outside=$outside bounds=$left,$top,$right,$bottom spin=$spin tint=$tint overlap=$overlap"
}

$layerKey = [Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
$feed = "$profileRoot/feed"
$params = @{ PublicKey="$profileRoot/layers.der"; Cache=$cache; Bucket=0 }
$active = "$cache/active.bepack"
$accepted = "$cache/bundle/accepted.be4"
try {
    [IO.File]::WriteAllBytes($params.PublicKey,$layerKey.ExportSubjectPublicKeyInfo())
    & "$PSScriptRoot/../publish-bundle.ps1" -Graph "$PSScriptRoot/../../assets/layers.graph.json" -OutDir $feed -Version 1 -Signer $layerKey -CookCache "$profileRoot/cook"
    $warm = Get-Content -Raw -Path "$feed/*.becat"
    $cool = $warm.Replace('BPK2:10000:main','BPK2:10000:night')
    if ($cool -ceq $warm) { throw 'Missing main reference group' }

    # Old independent files in the user cache must not override this
    # embedded profile, either initially or on removal of a complete bundle.
    [IO.File]::WriteAllText($override,'255')
    [IO.File]::WriteAllBytes($texture,[byte[]]@(66,84,88,49,1,0,0,0,1,0,0,0,0,0,0,255))
    & "$PSScriptRoot/../cook-scene.ps1" -OutFile $mesh
    Start-Probe
    if ((Read-Frame 'layers-ignore-loose' 0) -ne $base) { throw 'Independent cache displaced embedded layers' }
    & $bundleUpdater @params -SourceDir $feed
    $mainHash = Read-Frame 'layers-main'
    $main = Frame-Words
    Set-TestCatalog 2 $cool
    $upgrade = & $bundleUpdater @params -SourceDir $feed
    $upgrade
    if ($upgrade -notmatch 'version=2 fetched=1 reused=3') { throw 'Only the array should change between groups' }
    $nightHash = Read-Frame 'layers-night'
    $night = Frame-Words
    $null = Read-Frame 'layers-animated' 66
    $animated = Frame-Words

    $pack = [IO.File]::ReadAllBytes($active)
    $record = [IO.File]::ReadAllBytes($accepted)
    $recordHash = (Get-FileHash $accepted).Hash
    $imageHash = (Get-FileHash $active).Hash
    $meshLength = [BitConverter]::ToInt32($pack,8)
    $textureLength = [BitConverter]::ToInt32($pack,12)
    $offset = 24+$meshLength
    # The very same texels are a valid single image when stacked vertically,
    # but the signed scene still references layer 2.
    $flat = [byte[]]::new($textureLength)
    [Buffer]::BlockCopy($pack,$offset,$flat,0,$textureLength)
    $w = [int][BitConverter]::ToUInt16($flat,4)
    $h = [int][BitConverter]::ToUInt16($flat,6)
    $flat[3]=49
    [BitConverter]::GetBytes($w).CopyTo($flat,4)
    [BitConverter]::GetBytes(2*$h).CopyTo($flat,8)
    $wrong = $cool -creplace '(?m)^A:cool:BE3:.*$',(Test-Leaf cool 3 $flat)
    Set-TestCatalog 3 $wrong
    Reject-LayerPair { & $bundleUpdater @params -SourceDir $feed }
    if ((Get-FileHash $accepted).Hash -ne $recordHash -or (Get-FileHash $active).Hash -ne $imageHash -or
        (Read-Frame 'layers-signed-mismatch') -ne $nightHash) { throw 'Mismatched update damaged the committed set' }
    # Revalidate the same invalid combination in an offline record.
    $line = [IO.File]::ReadAllText("$feed/bundle.txt")
    [IO.File]::WriteAllText($accepted,'BPG1:'+[char]10+$line+[char]10+$wrong)
    try { Reject-LayerPair { & $bundleUpdater @params -Offline } }
    finally { [IO.File]::WriteAllBytes($accepted,$record) }
    if ((Get-FileHash $active).Hash -ne $imageHash) { throw 'Offline mismatch damaged the active override' }

    # Deliberately recompute the local BEP2 trailer. A changed tint marks
    # accidental acceptance even for invisible or reserved material codes.
    $codes = @{ negative=-1; reserved=255; fraction=264.5; high=516; missing=268 }
    $invalid = @($codes.Keys) + @('mixed','flat','zero','height','single','depth','budget','short','extra')
    foreach ($bad in $invalid) {
        $bytes = $pack.Clone()
        $bytes[4] = 3
        $bytes[20] = 0
        switch ($bad) {
            mixed { [BitConverter]::GetBytes([single]1).CopyTo($bytes,24+31*4) }
            flat { $flat.CopyTo($bytes,$offset) }
            zero { [BitConverter]::GetBytes([uint16]0).CopyTo($bytes,$offset+4) }
            height { [BitConverter]::GetBytes([uint16]2049).CopyTo($bytes,$offset+6) }
            single { $bytes[$offset+8]=1 }
            depth { $bytes[$offset+8]=65 }
            budget {
                [BitConverter]::GetBytes([uint16]2048).CopyTo($bytes,$offset+4)
                [BitConverter]::GetBytes([uint16]2048).CopyTo($bytes,$offset+6)
            }
            short { $bytes[$offset+8]=3 }
            extra { [BitConverter]::GetBytes([uint16]1).CopyTo($bytes,$offset+6) }
            default {
                foreach ($lane in 31,42,53) {
                    [BitConverter]::GetBytes([single]$codes[$bad]).CopyTo($bytes,24+4*$lane)
                }
            }
        }
        $sha = [Security.Cryptography.SHA256]::Create()
        try { $sha.ComputeHash($bytes,0,$bytes.Length-32).CopyTo($bytes,$bytes.Length-32) } finally { $sha.Dispose() }
        [IO.File]::WriteAllBytes("$active.tmp",$bytes)
        [IO.File]::Move("$active.tmp",$active,$true)
        if ((Read-Frame "layers-invalid-$bad") -ne $nightHash) { throw "Invalid material committed: $bad" }
    }
    Stop-Probe 1 2 | Tee-Object -FilePath "$dir/renderer.txt" -Append

    & $bundleUpdater @params -Offline
    if ((Get-FileHash $active).Hash -ne $imageHash) { throw 'Offline repair did not recover the signed generation' }
    Start-Probe
    if ((Read-Frame 'layers-offline' 0) -ne $nightHash) { throw 'Offline layered restart differs' }
    Set-TestCatalog 3 ($cool -creplace '(?m)^A:sunset:BE1:.*$',(Test-Leaf sunset 1 ([byte[]]@(0,255,0))))
    & $bundleUpdater @params -SourceDir $feed
    $null = Read-Frame 'layers-tint'
    $tinted = Frame-Words
    [byte[]]$pair = @(66,84,88,50,1,0,1,0,2,0,0,0,255,255,255,255,255,255,255,255)
    Set-TestCatalog 4 ($cool -creplace '(?m)^A:cool:BE3:.*$',(Test-Leaf cool 3 $pair))
    & $bundleUpdater @params -SourceDir $feed
    $null = Read-Frame 'layers-white'
    $white = Frame-Words
    $pair[16]=$pair[17]=$pair[18]=0
    Set-TestCatalog 5 ($cool -creplace '(?m)^A:cool:BE3:.*$',(Test-Leaf cool 3 $pair))
    & $bundleUpdater @params -SourceDir $feed
    $maskHash = Read-Frame 'layers-mask'
    $masked = Frame-Words

    # Relocate the same static binding to the highest legal layer.
    $model = [byte[]]::new($meshLength)
    [Buffer]::BlockCopy($pack,24,$model,0,$meshLength)
    for ($i=31*4; $i -lt $meshLength; $i+=11*4) {
        if ([BitConverter]::ToSingle($model,$i) -eq 264) { [BitConverter]::GetBytes([single]512).CopyTo($model,$i) }
    }
    [byte[]]$many = @(66,84,88,50,1,0,1,0,64,0,0,0)+(@(255,255,255,255)*63)+@(0,0,0,255)
    $lastLayer = $cool -creplace '(?m)^A:cool:BE3:.*$',(Test-Leaf cool 3 $many)
    Set-TestCatalog 6 ($lastLayer -creplace '(?m)^A:courtyard:BE2:.*$',(Test-Leaf courtyard 2 $model))
    & $bundleUpdater @params -SourceDir $feed
    if ((Read-Frame 'layers-64') -ne $maskHash) { throw 'Layer 64 did not match layer 2' }
    Remove-Item -LiteralPath $active
    if ((Read-Frame 'layers-reset') -ne $base) { throw 'Layered reset did not restore the embedded pair' }
    Stop-Probe 1 5 | Tee-Object -FilePath "$dir/renderer.txt" -Append
    if ($playerLog -notmatch 'BE4 texture depth=64') { throw 'Missing 64-layer upload' }
    Compare-Layers
} finally { $layerKey.Dispose() }
