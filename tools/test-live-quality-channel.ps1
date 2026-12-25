#requires -Version 7.5
using namespace System.Security.Cryptography
# Signed BE4 BPQ1 live quality override channel: publish + verify catalog header,
# signature chain, and Web parseCatalog quality payload.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$work = Join-Path $root "build/quality-channel/$([guid]::NewGuid().ToString('N'))"
[void][IO.Directory]::CreateDirectory($work)
Push-Location $root
$key = $null
try {
    $key = [ECDsa]::Create([ECCurve+NamedCurves]::nistP256)
    $spki = $key.ExportSubjectPublicKeyInfo()
    [IO.File]::WriteAllBytes("$work/public.der", $spki)
    $feed = Join-Path $work 'feed'
    $id = 'org.example.app'
    $out = @(& "$PSScriptRoot/publish-bundle.ps1" -Signer $key -Version 1 -Graph "$root/assets/player.graph.json" `
        -QualityTier 2 -QualityOverrides 'render_scale_percent=80,gi_probes=128' -ApplicationId $id -OutDir $feed `
        -CookCache "$root/build/graph-cache") 2>&1
    if ($LASTEXITCODE -ne 0 -or ($out -join "`n") -notmatch 'Published BE4:1:') { throw "Publish failed: $($out -join ' ')" }
    $index = [IO.File]::ReadAllText("$feed/bundle.txt")
    $parts = $index.Split(':')
    if ($parts.Count -ne 4 -or $parts[1] -cne '1') { throw 'Invalid BE4 index' }
    $catalog = [IO.File]::ReadAllText("$feed/$($parts[2]).becat")
    $header = ($catalog -split "`n")[0]
    if ($header -cne 'BPQ1:10000:main:2:gi_probes=128,render_scale_percent=80') { throw "Unexpected BPQ1 header: $header" }
    $sig = [Convert]::FromBase64String($parts[3])
    if (!$key.VerifyData([Text.Encoding]::ASCII.GetBytes("BEP1:${id}:BE4:1:$($parts[2])"), $sig,
        [HashAlgorithmName]::SHA256, [DSASignatureFormat]::IeeeP1363FixedFieldConcatenation)) {
        throw 'BE4 signature rejected'
    }
    $node = @'
import {readFileSync} from "node:fs";
import assert from "node:assert/strict";
const {parseCatalog} = await import(process.argv[4]);
const feed = process.argv[2], hash = process.argv[3];
const bytes = new Uint8Array(readFileSync(`${feed}/${hash}.becat`));
const parsed = parseCatalog(bytes, {BE2:8650836, BE3:16777228, BE5:6291456}, "", "org.example.app", {sprites:false,hasParticles:false});
assert.equal(parsed.rollout, 10000);
assert.equal(parsed.quality.tier, 2);
assert.deepEqual(parsed.quality.overrides, [["gi_probes",128],["render_scale_percent",80]]);
assert.ok(parsed.dependencies.length > 0);
assert.throws(()=>parseCatalog(new Uint8Array(Buffer.from("BPQ1:10000:main:9\nA:main:BE2:1:x\n"))), /BPQ1|invalid BE4 header/);
assert.throws(()=>parseCatalog(new Uint8Array(Buffer.from("BPQ1:10000:main:2:gi_probes=99999\nA:main:BE2:1:x\n"))), /BPQ1|invalid BE4 header/);
console.log("parseCatalog BPQ1 ok");
'@
    $script = Join-Path $work 'check.mjs'
    [IO.File]::WriteAllText($script, $node)
    $verified = @(node $script $feed $parts[2] "$root/web/bundle.mjs" 2>&1) -join "`n"
    if ($LASTEXITCODE -ne 0 -or $verified -notmatch 'parseCatalog BPQ1 ok') { throw "Web parse failed: $verified" }
    # Native Windows updater: BPQ1 catalog -> BEP5 player pack, canonical words.
    $cache = Join-Path $work 'native-cache'
    $updater = "$PSScriptRoot/update-bundle.ps1"
    $first = @(& $updater -SourceDir $feed -PublicKey "$work/public.der" -ApplicationId $id `
        -Cache $cache -Bucket 5000 -AssetGroup main) 2>&1
    if ($LASTEXITCODE -ne 0 -or ($first -join ' ') -notmatch 'BE4 active version=1') {
        throw "Native BPQ1 update failed: $($first -join ' ')"
    }
    $pack = [IO.File]::ReadAllBytes((Join-Path $cache 'active.bepack'))
    if ([Text.Encoding]::ASCII.GetString($pack,0,4) -cne 'BEP5' -or [BitConverter]::ToInt32($pack,64) -ne 2 -or
        [BitConverter]::ToInt32($pack,68) -ne 65 -or [BitConverter]::ToInt32($pack,72) -ne 80 -or
        [BitConverter]::ToInt32($pack,72+6*4) -ne 128 -or [BitConverter]::ToInt32($pack,72+13*4) -ne 60) {
        throw 'Invalid BEP5 quality payload'
    }
    $sha = [Convert]::ToHexStringLower([SHA256]::HashData($pack[0..($pack.Length-33)]))
    if ($sha -cne [Convert]::ToHexStringLower($pack[($pack.Length-32)..($pack.Length-1)])) {
        throw 'BEP5 checksum mismatch'
    }
    $offline = @(& $updater -Offline -PublicKey "$work/public.der" -ApplicationId $id `
        -Cache $cache -Bucket 5000 -AssetGroup main) 2>&1
    if ($LASTEXITCODE -ne 0 -or ($offline -join ' ') -notmatch 'BE4 active version=1' -or
        [Convert]::ToHexStringLower([IO.File]::ReadAllBytes((Join-Path $cache 'active.bepack'))) -cne
        [Convert]::ToHexStringLower($pack)) { throw "Offline BEP5 mismatch: $($offline -join ' ')" }
    # Signed but invalid BPQ1 headers must be rejected before activation.
    $body = (($catalog -split "`n" | Select-Object -Skip 1) -join "`n")
    $badHeaders = @(
        'BPQ1:10000:main:9:gi_probes=128',
        'BPQ1:10000:main:2:gi_probes=99999',
        'BPQ1:10000:main:2:target_fps=45',
        'BPQ1:10000:main:2:virtual_shadow_map=2',
        'BPQ1:10000:main:2:gi_probes=1,gi_probes=2'
    )
    foreach ($bad in $badHeaders) {
        $dir = Join-Path $work ("bad-" + [guid]::NewGuid().ToString('N'))
        [void][IO.Directory]::CreateDirectory($dir)
        Copy-Item "$feed/*" $dir -Force
        $text = "$bad`n$body"
        $hash = [Convert]::ToHexStringLower([SHA256]::HashData([Text.Encoding]::ASCII.GetBytes($text)))
        $msg = "BE4:1:$hash"
        $sig = [Convert]::ToBase64String($key.SignData([Text.Encoding]::ASCII.GetBytes("BEP1:${id}:$msg"),
            [HashAlgorithmName]::SHA256, [DSASignatureFormat]::IeeeP1363FixedFieldConcatenation))
        [IO.File]::WriteAllText("$dir/$hash.becat",$text)
        [IO.File]::WriteAllText("$dir/bundle.txt","$msg`:$sig")
        $badOut = @(try {
            & $updater -SourceDir $dir -PublicKey "$work/public.der" -ApplicationId $id `
                -Cache (Join-Path $dir 'cache') -Bucket 5000 -AssetGroup main 2>&1
        } catch { "rejected: $_" })
        if (($badOut -join ' ') -notmatch 'rejected: Invalid BPQ1') {
            throw "Invalid BPQ1 accepted or wrong reason: $bad => $($badOut -join ' ')"
        }
    }
    [ordered]@{ ok = $true; format = 'BPQ1'; tier = 2; overrides = 'gi_probes=128,render_scale_percent=80';
        signature = 'ok'; web = 'ok'; native = 'BEP5'; rejected = $badHeaders.Count } | ConvertTo-Json -Compress
} finally {
    if ($null -ne $key) { $key.Dispose() }
    Pop-Location
}
