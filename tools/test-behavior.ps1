#requires -Version 7.5
using namespace System.Security.Cryptography
param()
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$dir = [IO.Directory]::CreateDirectory("$root/build/behavior-tests/$([guid]::NewGuid().ToString('N'))").FullName
$src = [IO.Directory]::CreateDirectory("$dir/assets").FullName
Copy-Item "$root/assets/*.json" -Destination $src
$graph = "$src/behavior.graph.json"
$scene = "$src/behavior.scene.json"
$doc = [IO.File]::ReadAllText($scene)
$reader = "$PSScriptRoot/read-scene.ps1"
$check = "$PSScriptRoot/update-player.ps1"
$publish = "$PSScriptRoot/publish-bundle.ps1"
$updater = "$PSScriptRoot/update-bundle.ps1"
$negative = 0
function Expect([bool]$Pass, [string]$Why) { if (!$Pass) { throw $Why } }
function Reject([scriptblock]$Action,[string]$Reason) {
    try { & $Action | Out-Null } catch {
        if ($_.Exception.Message -notmatch $Reason) { throw }
        $script:negative++
        return
    }
    throw "Expected rejection: $Reason"
}
function Alter([byte[]]$Data,[int]$Index,[float]$Value) {
    $copy = $Data.Clone()
    [BitConverter]::GetBytes($Value).CopyTo($copy,4*$Index)
    return ,$copy
}
$signer = [ECDsa]::Create([ECCurve+NamedCurves]::nistP256)
try {
    [IO.File]::WriteAllBytes("$dir/public.der",$signer.ExportSubjectPublicKeyInfo())
    $local = @{Cache="$dir/accepted";PublicKey="$dir/public.der"}
    $release = @{Graph=$graph;CookCache="$dir/cook";Signer=$signer;OutDir="$dir/feed"}
    $first = & "$PSScriptRoot/cook-graph.ps1" $graph -Cache "$dir/cook"
    $one = & $reader $scene -StateId 20 | ConvertFrom-Json
    Expect ($one.key -eq 27 -and $one.initial -eq 10 -and $one.state.id -eq 20 -and
        ($one.incoming -join ',') -ceq '10.primary,30.secondary' -and !$one.nodes) 'Incorrect state query'
    Reject { & $reader $scene -StateId 99 } 'Unknown behavior state'
    Reject { & $reader "$src/player.scene.json" -StateId 10 } 'no behavior table'
    [IO.File]::WriteAllText("$dir/bad.json",$doc.Replace('"speed":1','"speed":2,"speed":1'))
    Reject { & $reader "$dir/bad.json" } 'duplicate|repeated|speed'
    $mesh = [IO.File]::ReadAllBytes($first.Assets.arena.Path)
    $night = [IO.File]::ReadAllBytes($first.Assets.alternate.Path)
    Expect ($mesh.Length -eq 4704 -and $night.Length -eq 4704) 'Expected 32 triangles plus header and behavior'
    Expect ([Convert]::ToHexString($mesh,480,4224) -ceq [Convert]::ToHexString($night,480,4224)) 'Vertices changed'
    [float[]]$words = [float[]]::new(1176)
    [Buffer]::BlockCopy($mesh,0,$words,0,$mesh.Length)
    Expect (([int[]]$words[21..47] -join ',') -ceq '-16777216,27,10,10,20,30,0,0,1,-1,0,20,10,30,0,0,0,3462041,350,30,10,20,120,10,-3,16498468,1000') 'Cooked words or defaults differ'
    $layers = 0
    & $check -Scene -ValidatePayload $mesh -LayerCount ([ref]$layers)
    Expect ($layers -eq 2) 'Incorrect vertex offset'
    Reject { & $check -Scene -ValidatePayload $mesh -Independent } 'requires a BE4'
    Reject { & $check -Scene -ValidatePayload ([byte[]]$mesh[0..479]) } 'requires visible geometry'
    foreach ($index in 22..119) {
        $bad = Alter $mesh $index ([float]::NaN)
        Reject { & $check -Scene -ValidatePayload $bad } 'Invalid behavior number'
    }
    foreach ($pair in @(
        (22,0),(22,65536),(23,0),(23,2),(24,0),(24,-1),(25,99),(26,-3),(27,120),(28,20),
        (29,-31),(29,31),(30,-2),(31,10001),(31,-10001),(32,10),(32,9),(32,1.5),(40,65536),
        (43,0),(43,-2),(43,65536),(44,31),(46,16777216),(54,1),(119,2)
    )) {
        $bad = Alter $mesh $pair[0] $pair[1]
        Reject { & $check -Scene -ValidatePayload $bad } 'behavior'
    }
    Reject { & $check -Scene -ValidatePayload (Alter $mesh 130 2) } 'Invalid rotation'
    Reject { & $check -Scene -ValidatePayload (Alter $mesh 120 -16777216) } 'Invalid float'
    foreach ($pair in @(
        ('"key": 27','"key": 0'),('"initial": 10','"initial": 29'),('"id":10','"id":20'),
        ('"id":10','"id":true'),('"id":10','"id":1.5'),('"primary":20','"primary":65536'),
        ('"primary":20','"primary":11'),('"speed":1','"speed":31'),('"speed":1','"speed":-31'),
        ('"speed":1','"speed":"1"'),('"speed":1','"speed":null'),('"speed":1','"timer":3'),
        ('"after":120','"after":0'),('"next":10','"next":0'),('"lift":350','"lift":-10001'),
        ('"rgb":"34D399"','"rgb":"bad"'),('"key": 27','"key": 27, "code": "run"')
    )) {
        [IO.File]::WriteAllText("$dir/bad.json",$doc.Replace($pair[0],$pair[1]))
        Reject { & $reader -Scene "$dir/bad.json" } 'behavior|Unknown field'
    }
    $edited = $doc | ConvertFrom-Json -AsHashtable
    [array]::Reverse($edited.behavior.states)
    $edited | ConvertTo-Json -Depth 10 | Set-Content "$dir/sorted.json"
    & "$PSScriptRoot/cook-scene.ps1" -Scene "$dir/sorted.json" -OutFile "$dir/sorted.bemesh"
    Expect ((Get-FileHash "$dir/sorted.bemesh").Hash -eq $first.Assets.arena.Digest) 'Source ordering changed output'
    $edited.behavior.states = @(1..12 | ForEach-Object { @{id=$_;primary=1;secondary=2;after=65535;next=3;speed=-30;lift=10000;rgb='FFFFFF'} })
    $edited.behavior.key = 65535
    $edited | ConvertTo-Json -Depth 10 | Set-Content "$dir/max.json"
    & "$PSScriptRoot/cook-scene.ps1" -Scene "$dir/max.json" -OutFile "$dir/max.bemesh"
    & $check -Scene -ValidatePayload ([IO.File]::ReadAllBytes("$dir/max.bemesh"))
    $edited.behavior.states += @{id=13}
    $edited | ConvertTo-Json -Depth 10 | Set-Content "$dir/bad.json"
    Reject { & $reader -Scene "$dir/bad.json" } 'behavior states'

    # A bad signed independent BE2 must not replace the cache or displayed payload.
    [IO.File]::WriteAllText("$dir/single.json",$doc.Replace('"layer":2','"layer":1'))
    & "$PSScriptRoot/cook-scene.ps1" -Scene "$dir/single.json" -OutFile "$dir/single.bemesh" -Independent
    & "$PSScriptRoot/publish-player.ps1" -Signer $signer -Version 1 -Mesh "$dir/single.bemesh" -OutDir "$dir/single"
    & $check @local -SourceDir "$dir/single" -Scene
    $saved = (Get-FileHash "$dir/accepted/accepted.be2").Hash
    $bad = Alter ([IO.File]::ReadAllBytes("$dir/single.bemesh")) 25 999
    $hash = [Convert]::ToHexStringLower([SHA256]::HashData($bad))
    $message = "BE2:2:$hash"
    $sig = $signer.SignData([Text.Encoding]::ASCII.GetBytes($message),[HashAlgorithmName]::SHA256,[DSASignatureFormat]::IeeeP1363FixedFieldConcatenation)
    [IO.File]::WriteAllBytes("$dir/single/$hash.bemesh",$bad)
    [IO.File]::WriteAllText("$dir/single/scene.txt",$message+':'+[Convert]::ToBase64String($sig))
    Reject { & $check @local -SourceDir "$dir/single" -Scene } 'Missing behavior target'
    Expect ((Get-FileHash "$dir/accepted/accepted.be2").Hash -eq $saved) 'Poisoned BE2 cache'
    Expect ((Get-FileHash "$dir/accepted/active.bemesh").Hash -eq (Get-FileHash "$dir/single.bemesh").Hash) 'Poisoned BE2 scene'
    & $check @local -Offline -Scene

    & $publish @release -Version 1
    & $updater @local -SourceDir "$dir/feed"
    $manifest = (Get-FileHash "$dir/feed/bundle.txt").Hash
    [IO.File]::WriteAllText($scene,$doc.Replace('"primary":20','"primary":21'))
    Reject { & $publish @release -Version 2 } 'Missing behavior target'
    Expect ((Get-FileHash "$dir/feed/bundle.txt").Hash -eq $manifest) 'Changed manifest on bad edit'
    [IO.File]::WriteAllText($scene,$doc.Replace('"lift":350','"lift":600'))
    $status = & $publish @release -Version 2
    Expect ([bool]($status -match '^BPK2 cooked=arena reused=alternate,cues,warm$')) 'Expected only arena recook'
    $stats = & $updater @local -SourceDir "$dir/feed"
    Expect ([bool]($stats -match 'fetched=1 reused=3 bytes=4704')) 'Expected only one changed BE2 chunk'
    $digest = (Get-FileHash "$dir/accepted/active.bepack").Hash
    [IO.File]::WriteAllBytes("$dir/accepted/active.bepack",[byte[]](1,2,3))
    & $updater @local -Offline
    Expect ((Get-FileHash "$dir/accepted/active.bepack").Hash -eq $digest) 'Offline restore mismatch'
    "PASS behavior: $negative rejected inputs, 12 rows, order invariant, signed BE2, one BE4 chunk and offline recovery; $dir"
} finally { $signer.Dispose() }
