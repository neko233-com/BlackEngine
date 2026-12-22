#requires -Version 7.7
# Private source-only fixture. No GUI, editor, signing or distribution.
param()
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
function Check([bool]$Ok,[string]$Reason) { if (!$Ok) { throw $Reason } }
$lease=New-BeRunCache
try {
    $base=$lease.FullName
    $assets=[IO.Directory]::CreateDirectory("$base/assets").FullName
    $child=$assets
    foreach ($i in 1..5) { $child=Join-Path $child ("trench $i "+('a'*56)) }
    [void][IO.Directory]::CreateDirectory($child)
    $first=Join-Path $child '海床 stone.json'
    $second=Join-Path $child '岩层.json'
    $layer="$assets/reef.layers.json"
    $seed="$PSScriptRoot/../assets"
    [IO.File]::Copy("$seed/player.texture.json","$assets/sun.json")
    [IO.File]::Copy("$seed/stone.texture.json",$first)
    [IO.File]::Copy("$seed/layers.scene.json","$assets/main.scene")
    [IO.File]::WriteAllText("$first.meta",'{"format":"be.asset/1","guid":"123456789abc4abc8def123456789abc"}')
    $doc='{"format":"be.layers/1","layers":[{"id":1,"source":"sun.json"},{"id":2,"source":"guid:123456789abc4abc8def123456789abc"}]}'
    [IO.File]::WriteAllText($layer,$doc)
    $graph="$assets/game.graph.json"
    [IO.File]::WriteAllText($graph,'{"format":"blackengine.graph/1","default":"main","assets":{"sunset":{"rgb":"F45B40"},"room":{"scene":"main.scene"},"reef":{"texture":"reef.layers.json"}},"packages":{"main":["room","sunset","reef"]}}')
    $cook="$PSScriptRoot/cook-texture.ps1"
    $batch="$PSScriptRoot/cook-graph.ps1"
    $dest="$base/reef.betex"
    $deps=@()
    $argsMap=@{Texture=$layer;Cache="$base/cache";OutFile=$dest;Dependencies=[ref]$deps}
    $null=& $cook @argsMap
    $expected='0f4289030e102e9059a7b8aaf9ecce97b53a795ea1a3086dba08f261e497bf21'
    Check ($deps.Count -eq 2 -and $deps[1] -ceq $first -and (Get-BeSha256File $dest) -ceq $expected) 'GUID, layer order or BTX2 mismatch'
    $plan=& $batch $graph -Cache "$base/graph"
    Check ($plan.Assets.reef.Digest -ceq $expected -and $plan.Inputs.ContainsKey($first) -and $plan.Cooked.Count -eq 2) 'First graph import'
    [IO.File]::Move($first,$second)
    [IO.File]::Move("$first.meta","$second.meta")
    $null=& $cook @argsMap
    $hit=& $batch $graph -Cache "$base/graph"
    Check ($deps[1] -ceq $second -and $hit.Inputs.ContainsKey($second) -and !$hit.Inputs.ContainsKey($first) -and
        $hit.Reused.Count -eq 2 -and $hit.Assets.reef.Digest -ceq $expected) 'Move must resolve the new name and reuse cached pixels'
    $cacheFile=Get-ChildItem -LiteralPath "$base/cache" -Filter '*.betex'
    [IO.File]::WriteAllText($cacheFile.FullName,'BTX2-corrupt')
    $null=& $cook @argsMap
    Check ((Get-BeSha256File $cacheFile.FullName) -ceq $expected) 'Damaged cache was not regenerated'
    $denied=0
    $badLayers=[ordered]@{
        'Unknown asset GUID'=$doc.Replace('12345678','02345678')
        'Invalid layer path'=$doc.Replace('sun.json','../sun.json')
        'Expected ordered layer IDs'=$doc.Replace('"id":2','"id":1')
    }
    foreach ($case in $badLayers.GetEnumerator()) {
        [IO.File]::WriteAllText($layer,$case.Value)
        try { $null=& $cook @argsMap } catch {
            if (!$_.Exception.Message.Contains($case.Key)) { throw }
            $denied++
        }
    }
    [IO.File]::WriteAllText($layer,$doc)
    [IO.File]::WriteAllText($second,'{"format":"be.texture/1","rows":["x"],"palette":{}}')
    try { $null=& $cook @argsMap } catch {
        if (!$_.Exception.Message.Contains('Undefined palette character')) { throw }
        $denied++
    }
    Check ($denied -eq 4 -and (Get-BeSha256File $dest) -ceq $expected) 'Failed cook must preserve the last good output'
    [IO.File]::Copy("$assets/sun.json",$second,$true)
    $changed=& $batch $graph -Cache "$base/graph"
    Check ($changed.Cooked.Count -eq 1 -and $changed.Cooked[0] -ceq 'reef' -and $changed.Assets.reef.Digest -cne $expected) 'Changed subresource must invalidate only the array'
    [IO.File]::WriteAllText($layer,$doc.Replace('guid:123456789abc4abc8def123456789abc','sun.json'),[Text.UTF8Encoding]::new($true))
    $null=& $cook @argsMap -Rebuild
    Check ($deps.Count -eq 1 -and (Get-BeSha256File $dest) -ceq $changed.Assets.reef.Digest) 'Repeated slices must emit two layers but only one dependency'
    $null=& $cook -Texture "$seed/sprites.png" -OutFile "$base/sprites.betex" -Cache ''
    Check ((Get-BeSha256File "$base/sprites.betex") -ceq 'd92011563857241073f96de886885ad5e81bf40eb83df12fafe0ea4a1fb243d0') '512x512 PNG BTX1 mismatch'
    [ordered]@{ok=$true;path=[IO.Path]::GetRelativePath($assets,$first).Length;reused=$hit.Reused;recooked=$changed.Cooked;rejected=$denied;png='512x512'} | ConvertTo-Json -Compress
} finally { Close-BeRunCache $lease }
