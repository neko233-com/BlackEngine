# Dot-sourced by probe.ps1. Only the updater beside the tested executable
# is allowed to modify this isolated profile's BE4 records and chunk store.
$bundleUpdater = Join-Path (Split-Path -Parent $Exe) 'update-bundle.ps1'
$bundleArgs = @{ PublicKey="$profileRoot/bundle-key.der"; Cache=$cache; Bucket=0 }
$active = "$cache/active.bepack"
$accepted = "$cache/bundle/accepted.be4"
$source1 = "$profileRoot/bundle1"
$source2 = "$profileRoot/bundle2"
$source3 = "$profileRoot/bundle3"

# 256x257 RGBA8: a full 256 KiB chunk plus 1036 bytes.
$large = [byte[]]::new(12+256*257*4)
[Array]::Fill[byte]($large,255)
[Text.Encoding]::ASCII.GetBytes('BTX1').CopyTo($large,0)
[BitConverter]::GetBytes(256).CopyTo($large,4)
[BitConverter]::GetBytes(257).CopyTo($large,8)
for ($i=12; $i -lt $large.Length; $i+=4) { $large[$i] = 96 }
[IO.File]::WriteAllBytes("$profileRoot/large.betex",$large)
& "$PSScriptRoot/../cook-scene.ps1" -OutFile "$profileRoot/stock.bemesh"
$signer = [Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
try {
    [IO.File]::WriteAllBytes($bundleArgs.PublicKey,$signer.ExportSubjectPublicKeyInfo())
    $oldAssets = @{ Rgb='00FF00'; Mesh="$profileRoot/custom.bemesh"; Texture="$profileRoot/detail.betex" }
    $publisher = "$PSScriptRoot/../publish-bundle.ps1"
    & $publisher -Signer $signer -Version 1 @oldAssets -OutDir $source1
    & $publisher -Signer $signer -Version 2 -Rgb FF55FF -Mesh "$profileRoot/stock.bemesh" -Texture "$profileRoot/large.betex" -Audio $primaryPath -OutDir $source2 -Rollout 100
    & $publisher -Signer $signer -Version 3 @oldAssets -OutDir $source3
} finally { $signer.Dispose() }

# Compare both bundled generations against independent reference renders.
[IO.File]::WriteAllText($override,([int]0xFF55FF).ToString())
Copy-Item -LiteralPath "$profileRoot/stock.bemesh" -Destination $mesh
[IO.File]::WriteAllBytes($texture,$large)
Start-Probe
$bundleReference2 = Read-Frame 'bundle-reference' 0
if ($bundleReference2 -in $textured,$bundleReference1) { throw 'Indistinguishable BE4 fixtures' }
Remove-Item -LiteralPath $override,$mesh
Copy-Item -LiteralPath "$profileRoot/detail.betex" -Destination $texture
if ((Read-Frame 'bundle-independent') -ne $textured) { throw 'Independent controls failed' }

& $bundleUpdater @bundleArgs -SourceDir $source1
if ((Read-Frame 'bundle-v1') -ne $bundleReference1) { throw 'Mixed v1 bundle' }
Test-Input 'bundle-focus' A $bundleReference1
Test-Input 'bundle-fallback' S $bundleReference1
$pack1 = [IO.File]::ReadAllBytes($active)
$current = (Get-FileHash $active).Hash
$record = (Get-FileHash $accepted).Hash
[IO.File]::WriteAllText($override,'255')
& $bundleUpdater -Cache $cache -PublicKey $bundleArgs.PublicKey -Bucket 100 -SourceDir $source2
if ((Read-Frame 'bundle-skip') -ne $bundleReference1) { throw 'Unselected rollout or independent override won' }
Remove-Item -LiteralPath $override

$catalog = Get-Content -Path "$source2/*.becat" -Tail 1
if ($catalog -notmatch '^BE5:263180:') { throw 'Expected two-chunk BE5 dependency' }
$first,$last = $catalog.Split(':')[2].Split(',')
$tail = [IO.File]::ReadAllBytes("$source2/$last.bechunk")
Remove-Item -LiteralPath "$source2/$last.bechunk"
$rejected = $false
try { & $bundleUpdater @bundleArgs -SourceDir $source2 }
catch { if ($_.Exception.Message -notmatch $last) { throw }; $rejected = $true }
if (!$rejected -or (Get-FileHash "$cache/bundle/chunks/$first.bechunk").Hash -ne $first -or
    (Get-FileHash $active).Hash -ne $current -or (Get-FileHash $accepted).Hash -ne $record -or
    (Read-Frame 'bundle-incomplete') -ne $bundleReference1) { throw 'Partial download damaged v1 or lost staging' }

# A new updater process has no access to the first chunk except on disk.
Remove-Item -LiteralPath "$source2/$first.bechunk"
[IO.File]::WriteAllBytes("$source2/$last.bechunk",$tail)
$resumed = pwsh -NoProfile -File $bundleUpdater -Cache $cache -PublicKey $bundleArgs.PublicKey -Bucket 0 -SourceDir $source2
if ($LASTEXITCODE -or $resumed -notmatch 'version=2 fetched=1 reused=5 bytes=1036' -or
    (Read-Frame 'bundle-v2' 76) -ne $bundleReference2) { throw "Resume failed or mixed v2 bundle: $resumed" }
$resumed
$rejected = $false
try { & $bundleUpdater @bundleArgs -SourceDir $source1 }
catch { if ($_.Exception.Message -notmatch 'Stale') { throw }; $rejected = $true }
if (!$rejected -or (Read-Frame 'bundle-stale') -ne $bundleReference2) { throw 'Stale signed bundle applied' }

# Check the host separately. Rehash invalid headers and payloads to ensure
# rejection by the actual format validators, not just the SHA-256 gate.
$valid = [IO.File]::ReadAllBytes($active)
$textureOffset = 24+[BitConverter]::ToUInt32($valid,8)
$audioOffset = $textureOffset+[BitConverter]::ToUInt32($valid,12)
foreach ($bad in 'stale','conflict','digest','version','magic','padding','nongame','length','mesh','texture','audio','truncated') {
    $bytes = $valid.Clone()
    $bytes[4] = 3
    $bytes[20] = 0
    switch ($bad) {
        stale { $bytes = $pack1 }
        conflict { $bytes[4] = 2 }
        version { $bytes[4] = 0 }
        magic { $bytes[3] = 49 }
        padding { $bytes[23] = 1 }
        nongame { $bytes[3] = 51; $bytes[23] = 2 }
        length { $bytes[11] = 255 }
        mesh { [BitConverter]::GetBytes([single]::NaN).CopyTo($bytes,24) }
        texture { $bytes[$textureOffset] = 0 }
        audio { $bytes[$audioOffset+12] = 0 }
        truncated { [Array]::Resize[byte]([ref]$bytes,$bytes.Length-4) }
    }
    if ($bad -ne 'digest') {
        $sha = [Security.Cryptography.SHA256]::Create()
        try { $sha.ComputeHash($bytes,0,$bytes.Length-32).CopyTo($bytes,$bytes.Length-32) } finally { $sha.Dispose() }
    }
    [IO.File]::WriteAllBytes("$active.tmp",$bytes)
    [IO.File]::Move("$active.tmp",$active,$true)
    if ((Read-Frame "bundle-invalid-$bad") -ne $bundleReference2) { throw "Invalid BEP2 displaced v2: $bad" }
}
Test-Input 'bundle-secondary' R $bundleReference2
Remove-Item -LiteralPath $active
if ((Read-Frame 'bundle-reset') -ne $textured) { throw 'Independent fallback after BE4 removal failed' }
Stop-Probe 3 2 | Tee-Object -FilePath "$dir/renderer.txt" -Append
if ($playerLog -notmatch "(?s)BE5 bank=$bank2.*BE5 bank=$baseBank.*BE4 active=1.*$expectedBase.*BE5 bank=$bank1.*BE4 active=2.*BE5 play cue=1 gain=0 frames=60000 pcm=$primary.*BE5 play cue=2 gain=0 frames=5788 pcm=$secondary.*BE5 bank=$bank2") {
    throw 'BE4 omitted, mismatched or failed to reset audio'
}

& $bundleUpdater @bundleArgs -Offline
Start-Probe
if ((Read-Frame 'bundle-offline' 0) -ne $bundleReference2) { throw 'Cold restart lost signed bundle' }
Test-Input 'bundle-offline-focus' A $bundleReference2
Test-Input 'bundle-offline-play' S $bundleReference2
if ((Read-Frame 'bundle-animate-120' 66) -eq $bundleReference2) { throw 'Bundle animation stopped' }
& $bundleUpdater @bundleArgs -SourceDir $source3
if ((Read-Frame 'bundle-rollback') -ne $bundleReference1) { throw 'v3 failed to reinstate v1 assets' }
Stop-Probe 1 2 | Tee-Object -FilePath "$dir/renderer.txt" -Append
if ($playerLog -notmatch "(?s)BE5 bank=$bank1.*BE4 active=2.*BE5 live cue=1 samples=[1-9]\d* pcm=$primary.*BE5 bank=$baseBank.*BE4 active=3") {
    throw 'BE4 restart or rollback ignored its sound bank'
}
