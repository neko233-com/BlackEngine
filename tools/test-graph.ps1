#requires -Version 7.5
using namespace System.Security.Cryptography
param([switch]$CheckAppleExport)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$dir = [IO.Directory]::CreateDirectory("$PSScriptRoot/../build/graph-test/$([guid]::NewGuid().ToString('N'))").FullName
$assets = [IO.Directory]::CreateDirectory("$dir/assets").FullName
Copy-Item "$PSScriptRoot/../assets/player.*.json" -Destination $assets
$graph = "$assets/player.graph.json"
$original = [IO.File]::ReadAllText($graph)
$read = "$PSScriptRoot/read-graph.ps1"
$cook = "$PSScriptRoot/cook-graph.ps1"
$publish = "$PSScriptRoot/publish-bundle.ps1"
$cache = "$dir/cache"
$feed = "$dir/feed"
$pointer = "$feed/bundle.txt"
$rejected = 0
function Expect([bool]$Test,[string]$Why) { if (!$Test) { throw $Why } }
function Reject([scriptblock]$Run,[string]$Reason) {
    try { & $Run | Out-Null } catch {
        if ($_.Exception.Message -notmatch $Reason) { throw }
        $script:rejected++
        return
    }
    throw "Expected rejection: $Reason"
}
function Save([string]$Text) { [IO.File]::WriteAllText($graph,$Text) }
function Write-Wav([string]$Path,[int16]$Sample) {
    $writer = [IO.BinaryWriter]::new([IO.File]::Create($Path))
    try {
        $writer.Write('RIFF'.ToCharArray()); $writer.Write([int]38)
        $writer.Write('WAVEfmt '.ToCharArray()); $writer.Write([int]16)
        $writer.Write([int16]1); $writer.Write([int16]1)
        $writer.Write([int]48000); $writer.Write([int]96000)
        $writer.Write([int16]2); $writer.Write([int16]16)
        $writer.Write('data'.ToCharArray()); $writer.Write([int]2)
        $writer.Write($Sample)
    } finally { $writer.Dispose() }
}
function Check-Archive([string]$Group,[bool]$Sound) {
    & "$PSScriptRoot/player.ps1" ios -Graph $graph -AssetGroup $Group -Bundle -UpdateUrl 'https://example.invalid/test' -PublicKey "$dir/public.der" -OutDir "$dir/$Group" | Out-Null
    $zip = [IO.Compression.ZipFile]::OpenRead("$dir/$Group/BlackEngine-iOS.zip")
    try {
        Expect ($null -ne $zip.GetEntry('Player/default.betex')) 'No embedded texture'
        Expect (($null -ne $zip.GetEntry('Player/default.beaudio')) -eq $Sound) 'Wrong embedded audio'
        Expect ($null -ne $zip.GetEntry('Player/blackengine.cpp') -and $null -ne $zip.GetEntry('Player/Player.metal')) 'Missing native sources'
        Expect (!($zip.Entries.FullName -match '\.(html|js|wasm|mjs)$')) 'Web content in iOS export'
        foreach ($name in 'Feed.swift','BundleFeed.swift') {
            $stream = $zip.GetEntry("Player/$name").Open()
            try { $digest = [Convert]::ToHexString([SHA256]::HashData($stream)) } finally { $stream.Dispose() }
            Expect ($digest -ceq (Get-FileHash "$PSScriptRoot/ios/$name").Hash) "Stale iOS $name"
        }
        $reader = [IO.StreamReader]::new($zip.GetEntry('Player/updates.json').Open())
        try { $config = $reader.ReadToEnd() | ConvertFrom-Json } finally { $reader.Dispose() }
        Expect ($config.bundle -and $config.assetGroup -ceq $Group) 'Wrong Apple selector'
    } finally { $zip.Dispose() }
}
$key = [ECDsa]::Create([ECCurve+NamedCurves]::nistP256)
try {
    [IO.File]::WriteAllBytes("$dir/public.der",$key.ExportSubjectPublicKeyInfo())
    $argsPublish = @{Graph=$graph;Signer=$key;OutDir=$feed;CookCache=$cache}
    $quiet = & $read $graph -AssetGroup quiet
    Expect (((& $read $graph -Impact cues) -join ',') -ceq 'root night,root main') 'Wrong audio impact'
    Expect (((& $read $graph -Impact tile) -join ',') -ceq 'partial world,root night,root quiet,root main') 'Wrong shared impact'
    Reject { & $read $graph -Impact unknown } 'Unknown graph ID'
    Expect ($quiet.Selected.psbase.Count -eq 3 -and !$quiet.Selected.Contains('audio')) 'Unselected audio resolved'
    Reject { & $read $graph -AssetGroup world } 'incomplete'
    Reject { & $read $graph -AssetGroup absent } 'incomplete'
    Reject { & $read $graph -AssetGroup '../main' } 'Invalid graph ID'
    Reject { & "$PSScriptRoot/player.ps1" ios -Graph $graph -Audio 'x' } 'cannot be combined'
    $cold = & $cook $graph -Cache $cache
    Expect (($cold.Cooked -join ',') -ceq 'courtyard,cues,tile' -and !$cold.Reused.Count) 'Cold cook'
    $warm = & $cook $graph -Cache $cache
    Expect (!$warm.Cooked.Count -and $warm.Reused.Count -eq 3) 'Warm cache miss'
    # A tampered cache object must be rebuilt before publication.
    [IO.File]::WriteAllBytes($warm.Assets.tile.Path,[byte[]](1,2,3))
    $repair = & $cook $graph -Cache $cache
    Expect (($repair.Cooked -join ',') -ceq 'tile' -and $repair.Assets.tile.Digest -ceq $cold.Assets.tile.Digest) 'Cache repair'
    & $publish @argsPublish -Version 1
    $v1 = [IO.File]::ReadAllText($pointer)
    $hash = $v1.Split(':')[2]
    Expect (@(Get-ChildItem "$feed/*.bechunk").Count -eq 5) 'Shared chunks duplicated'
    Save ($original.Replace('["world","sunset"]','["sunset","world"]').Replace('"world":','"world" :'))
    & $publish @argsPublish -Version 2 -SkipUnchanged
    Expect ([IO.File]::ReadAllText($pointer) -ceq $v1) 'No-op republished'
    & $publish @argsPublish -Version 2
    Expect ([IO.File]::ReadAllText($pointer).Split(':')[2] -ceq $hash) 'Source ordering changed content ID'
    $before = (Get-FileHash $pointer).Hash
    foreach ($invalid in @(
        @($original.Replace('"main":','"main": [], "main":'),'Duplicate'),
        @($original.Replace('"world":','"tile":'),'Invalid package'),
        @($original.Replace('["courtyard","tile"]','["main"]'),'Cyclic'),
        @($original.Replace('["quiet","cues"]','["quiet","quiet"]'),'Repeated'),
        @($original.Replace('["quiet","cues"]','["quiet","alien"]'),'Missing'),
        @($original.Replace('["quiet","cues"]','["quiet","moonlight"]'),'Conflicting'),
        @($original.Replace('"default": "main"','"default": "world"'),'incomplete'),
        @($original.Replace('player.scene.json','../outside.json'),'Invalid asset path'),
        @($original.Replace('player.texture.json','C:/tmp.png'),'Invalid asset path'),
        @($original.Replace('player.audio.json','foo\bar.wav'),'Invalid asset path'),
        @($original.Replace('player.scene.json','nul.json'),'Invalid asset path'),
        @($original.Replace('"sunset":','"Sunset":'),'Invalid graph ID')
    )) {
        Save $invalid[0]
        Reject { & $publish @argsPublish -Version 3 } $invalid[1]
        Expect ((Get-FileHash $pointer).Hash -ceq $before) 'Invalid graph overwrote release'
    }
    $doc = $original | ConvertFrom-Json -AsHashtable
    $doc.packages['diamond'] = @('main','world','tile')
    $doc.default = 'diamond'
    for ($i=0; $i -lt 502; ++$i) {
        $name = "p$i"
        $doc.packages[$name] = @($doc.default,'world')
        $doc.default = $name
    }
    Save ($doc | ConvertTo-Json -Depth 6)
    $large = & $read $graph
    Expect ($large.Selected.psbase.Count -eq 4 -and $large.Packages.psbase.Count -eq 507) '512 node graph'
    $doc.packages['overflow'] = @('main')
    Save ($doc | ConvertTo-Json -Depth 6)
    Reject { & $read $graph } '512'
    Save $original
    if ($CheckAppleExport) { Check-Archive quiet $false; Check-Archive night $true }
    $other = "$assets/second.json"
    $scene = [IO.File]::ReadAllText("$assets/player.scene.json")
    [IO.File]::WriteAllText($other,$scene)
    Save ($original.Replace('"courtyard":','"second":{"scene":"second.json"}, "courtyard":'))
    $shared = & $cook $graph -Cache $cache
    Expect (!$shared.Cooked.Count -and $shared.Assets.second.Digest -ceq $shared.Assets.courtyard.Digest) 'Identical source not shared'
    [IO.File]::WriteAllText($other,$scene.Replace('F7BE46','12DEAB'))
    $delta = & $cook $graph -Cache $cache
    Expect (($delta.Cooked -join ',') -ceq 'second' -and $delta.Assets.second.Digest -cne $delta.Assets.courtyard.Digest) 'Unaffected scene rebuilt'
    $wav = "$assets/fx/hit.wav"
    [void][IO.Directory]::CreateDirectory("$assets/fx")
    Write-Wav $wav 31
    [IO.File]::WriteAllText("$assets/player.audio.json",'{"format":"be.audio/1","clips":[{"id":1,"name":"hit","wav":"fx/hit.wav"}]}')
    $first = & $cook $graph -Cache $cache
    $time = [IO.File]::GetLastWriteTimeUtc($wav)
    Write-Wav $wav 32
    [IO.File]::SetLastWriteTimeUtc($wav,$time)
    $second = & $cook $graph -Cache $cache
    Expect (($second.Cooked -join ',') -ceq 'cues' -and $second.Assets.cues.Digest -cne $first.Assets.cues.Digest) 'WAV bytes not tracked'
    [IO.File]::WriteAllText("$assets/player.audio.json",'{"format":"be.audio/1","clips":[{"id":1,"name":"hit","wav":"../outside.wav"}]}')
    Reject { & $publish @argsPublish -Version 3 } 'Invalid WAV dependency path'
    Expect ((Get-FileHash $pointer).Hash -ceq $before) 'Broken WAV dependency overwrote last release'
    "PASS graph: 512 nodes, $rejected rejections, order stable, cache repair, scene + WAV incremental, iOS export=$CheckAppleExport ($dir)"
} finally { $key.Dispose() }
