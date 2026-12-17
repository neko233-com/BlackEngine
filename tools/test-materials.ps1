#requires -Version 7.5
# Authoring and signed transport, independent of a renderer or a graphics driver.
using namespace System.Security.Cryptography
param([switch]$CheckAppleExport)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$dir = [IO.Directory]::CreateDirectory("$PSScriptRoot/../build/material-tests/$([guid]::NewGuid().ToString('N'))").FullName
$src = [IO.Directory]::CreateDirectory("$dir/assets").FullName
Copy-Item "$PSScriptRoot/../assets/*.json" -Destination $src
$graph = "$src/layers.graph.json"
$scene = "$src/layers.scene.json"
$cache = "$dir/cook"
$check = "$PSScriptRoot/update-player.ps1"
$publish = "$PSScriptRoot/publish-bundle.ps1"
$cook = "$PSScriptRoot/cook-graph.ps1"
$updater = "$PSScriptRoot/update-bundle.ps1"
$player = "$PSScriptRoot/player.ps1"
$negative = 0
function Expect([bool]$Condition, [string]$Failure) { if (!$Condition) { throw $Failure } }
function Reject([scriptblock]$Action, [string]$Pattern) {
    try { & $Action | Out-Null } catch {
        if ($_.Exception.Message -notmatch $Pattern) { throw }
        $script:negative++
        return
    }
    throw "Expected error matching $Pattern"
}
function Read-Bytes([string]$Path) { return ,([IO.File]::ReadAllBytes($Path)) }
$key = [ECDsa]::Create([ECCurve+NamedCurves]::nistP256)
try {
    [IO.File]::WriteAllBytes("$dir/public.der",$key.ExportSubjectPublicKeyInfo())
    $local = @{Cache="$dir/pending";PublicKey="$dir/public.der"}
    $release = @{Graph=$graph;CookCache=$cache;Signer=$key;OutDir="$dir/feed"}
    $first = & $cook $graph -Cache $cache
    $mesh = Read-Bytes $first.Assets.courtyard.Path
    $tex = Read-Bytes $first.Assets.warm.Path
    $alt = Read-Bytes $first.Assets.cool.Path
    Expect ($tex.Length -eq 524 -and $alt.Length -eq 524 -and $mesh.Length -eq 4308) 'Unexpected cooked sizes'
    Expect ([Convert]::ToHexString($tex,0,268) -ceq [Convert]::ToHexString($alt,0,268) -and
            [Convert]::ToHexString($tex,268,256) -cne [Convert]::ToHexString($alt,268,256)) 'Only the second slice should change'
    $depth = 0
    & $check -Scene -ValidatePayload $mesh -PairedTexture $tex -LayerCount ([ref]$depth)
    Expect ($depth -eq 2) 'Bindings should require exactly two slices'
    $codes = for ($i=31; $i -lt $mesh.Length/4; $i+=11) { [BitConverter]::ToSingle($mesh,4*$i) }
    Expect (@($codes -eq 264).Count -eq 18 -and @($codes -eq 1).Count -eq 36 -and @($codes -eq 0).Count -eq 42) 'Unexpected per-node surface lanes'
    & "$PSScriptRoot/cook-texture.ps1" -Texture "$src/player.texture.json" -OutFile "$dir/one.betex" | Out-Null
    $single = Read-Bytes "$dir/one.betex"
    Reject { & $check -Scene -ValidatePayload $mesh -PairedTexture $single } 'Missing texture layer'
    Reject { & "$PSScriptRoot/publish-player.ps1" -Signer $key -Version 1 -OutDir "$dir/independent" -Mesh $first.Assets.courtyard.Path } 'requires a BE4'
    Reject { & $publish -Signer $key -Version 1 -OutDir "$dir/fixed" -Mesh $first.Assets.courtyard.Path -Texture "$dir/one.betex" -Rgb 102030 } 'Missing texture layer'
    Expect (![IO.File]::Exists("$dir/fixed/bundle.txt")) 'Published an invalid fixed pair'
    Reject { & $player ios -Scene $scene -Texture "$src/player.texture.json" -OutDir "$dir/bad" } 'Missing texture layer'
    Reject { & $player web -Graph $graph -UpdateUrl 'https://example.invalid' -PublicKey "$dir/public.der" -OutDir "$dir/bad" } 'requires a BE4'
    foreach ($n in -1,2,255,256.5,516,[float]::NaN,[float]::PositiveInfinity) {
        $bad = $mesh.Clone()
        [BitConverter]::GetBytes([float]$n).CopyTo($bad,4*31)
        Reject { & $check -Scene -ValidatePayload $bad } 'Invalid (rotation|float)'
    }
    $bad = $mesh.Clone()
    [BitConverter]::GetBytes([float]264).CopyTo($bad,4*42)
    Reject { & $check -Scene -ValidatePayload $bad } 'Mixed material'
    foreach ($n in 0,1,3,65,[uint32]::MaxValue) {
        $bad = $tex.Clone()
        [BitConverter]::GetBytes([uint32]$n).CopyTo($bad,8)
        Reject { & $check -Texture -ValidatePayload $bad } 'Invalid texture'
    }
    $spec = [IO.File]::ReadAllText($scene)
    foreach ($replace in '"layer":65','"layer":-1','"layer":2.5','"layer":"2"','"layer":false') {
        [IO.File]::WriteAllText("$dir/bad.json",$spec.Replace('"layer":2',$replace))
        Reject { & "$PSScriptRoot/read-scene.ps1" -Scene "$dir/bad.json" } 'Invalid layer'
    }
    foreach ($flag in 'spin','tint') {
        [IO.File]::WriteAllText("$dir/bad.json",$spec.Replace(('"{0}":false' -f $flag),('"{0}":1' -f $flag)))
        Reject { & "$PSScriptRoot/read-scene.ps1" -Scene "$dir/bad.json" } "Invalid $flag"
    }
    & $publish @release -Version 1
    $stats = & $updater @local -SourceDir "$dir/feed"
    Expect ($stats -match 'fetched=4 reused=0 bytes=57855') 'Initial graph selection'
    $index = (Get-FileHash "$dir/feed/bundle.txt").Hash
    $orig = [IO.File]::ReadAllText($graph)
    [IO.File]::WriteAllText($graph,$orig.Replace('cool.layers.json','player.texture.json'))
    Reject { & $publish @release -Version 2 } 'Missing texture layer in package night'
    Expect ((Get-FileHash "$dir/feed/bundle.txt").Hash -ceq $index) 'Invalid unselected pair replaced index'
    [IO.File]::WriteAllText($graph,$orig.Replace('"default": "main"','"default": "night"'))
    & $publish @release -Version 2
    $stats = & $updater @local -SourceDir "$dir/feed"
    Expect ($stats -match 'fetched=1 reused=3 bytes=524') 'Expected one changed texture array'
    $pack = "$dir/pending/active.bepack"
    $digest = (Get-FileHash $pack).Hash
    [IO.File]::WriteAllBytes($pack,[byte[]](1,2,3,4))
    & $updater @local -Offline | Out-Null
    Expect ((Get-FileHash $pack).Hash -ceq $digest) 'Offline restoration mismatch'
    $stone = "$src/stone.texture.json"
    $stamp = [IO.File]::GetLastWriteTimeUtc($stone)
    $old = [IO.File]::ReadAllText($stone)
    [IO.File]::WriteAllText($stone,$old.Replace('B04128','D44010'))
    [IO.File]::SetLastWriteTimeUtc($stone,$stamp)
    $changed = & $cook $graph -Cache $cache
    Expect (($changed.Cooked -join ',') -ceq 'warm' -and $changed.Assets.warm.Digest -cne $first.Assets.warm.Digest -and
            $changed.Assets.cool.Digest -ceq $first.Assets.cool.Digest) 'Wrong dependency invalidation'
    $shared = "$src/player.texture.json"
    [IO.File]::WriteAllText($shared,([IO.File]::ReadAllText($shared)).Replace('293450','713452'))
    $both = & $cook $graph -Cache $cache
    Expect (($both.Cooked -join ',') -ceq 'cool,warm' -and ($both.Reused -join ',') -ceq 'courtyard,cues') 'Shared layer did not invalidate both sets'
    if ($CheckAppleExport) {
        & $player ios -Graph "$PSScriptRoot/../assets/layers.graph.json" -OutDir "$dir/apple" -Bundle -AssetGroup main -PublicKey "$dir/public.der" -UpdateUrl https://example.invalid/test | Out-Null
        $zip = [IO.Compression.ZipFile]::OpenRead("$dir/apple/BlackEngine-iOS.zip")
        try {
            foreach ($file in 'Player.metal','Feed.swift','BundleFeed.swift','Player.swift','default.betex') {
                $stream = $zip.GetEntry("Player/$file").Open()
                try { $sha = [Convert]::ToHexString([SHA256]::HashData($stream)) } finally { $stream.Dispose() }
                $expected = if ($file -eq 'default.betex') { $first.Assets.warm.Digest } else { (Get-FileHash "$PSScriptRoot/ios/$file").Hash }
                Expect ($sha -eq $expected) "Stale or missing Apple file: $file"
            }
        } finally { $zip.Dispose() }
    }
    "PASS BTX2: $negative rejections, two-layer geometry, incremental dependencies, BE4 selected replacement + offline, Apple export=$CheckAppleExport; $dir"
} finally { $key.Dispose() }
