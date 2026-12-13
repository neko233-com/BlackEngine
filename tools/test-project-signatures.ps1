#requires -Version 7.5
# Same signer, same assets, different local identities. No private material is written.
using namespace System.Security.Cryptography
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = [IO.Directory]::CreateDirectory("$PSScriptRoot/../build/signature-tests/$([guid]::NewGuid().ToString('N'))").FullName
$project = "$root/game"
$a = 'org.example.first'
$b = 'org.example.second'
$graph = "$project/assets/game.graph.json"
$rejects = 0
function Reject([scriptblock]$Action, [string]$Reason) {
    try { $null = & $Action } catch {
        if ($_.Exception.Message -notmatch $Reason) { throw }
        $script:rejects++
        return
    }
    throw "Expected rejection: $Reason"
}
function Digest($File) { (Get-FileHash -LiteralPath $File).Hash }
function Check-Head($File,$Kind,$Version,$Id) {
    $bytes = [IO.File]::ReadAllBytes($File)
    $text = [Text.Encoding]::ASCII.GetString($bytes)
    if ($bytes.Length -gt 192 -or $text -cnotmatch ('\A('+$Kind+':'+$Version+':([0-9a-f]{64})):([A-Za-z0-9+/]{86}==)\z')) {
        throw "Noncanonical manifest $File"
    }
    $body,$hash,$sig = $Matches[1],$Matches[2],[Convert]::FromBase64String($Matches[3])
    foreach ($scope in $a,$b,'') {
        $message = if ($scope) { 'BEP1:'+$scope+':'+$body } else { $body }
        $ok = $public.VerifyData([Text.Encoding]::ASCII.GetBytes($message),$sig,[HashAlgorithmName]::SHA256,[DSASignatureFormat]::IeeeP1363FixedFieldConcatenation)
        if ($ok -ne ($scope -ceq $Id)) { throw "Wrong signature domain $File / $scope" }
    }
    return $hash
}
$signer = [ECDsa]::Create([ECCurve+NamedCurves]::nistP256)
$public = [ECDsa]::Create($signer.ExportParameters($false))
try {
    $der = "$root/public.der"
    [IO.File]::WriteAllBytes($der,$public.ExportSubjectPublicKeyInfo())
    $null = & "$PSScriptRoot/templates.ps1" -Action Create -Project $project -Id demo2d -ScenePreset gameplay -ApplicationId $a
    $plan = & "$PSScriptRoot/cook-graph.ps1" -Graph $graph -Cache "$root/cook"
    $cases = @(
        @{head='manifest.txt';active='rgb.txt';source=@{Rgb='42DEAD'};flags=@{}}
        @{head='scene.txt';active='bemesh';source=@{Mesh=$plan.Assets.arena.Path};flags=@{Scene=$true}}
        @{head='texture.txt';active='betex';source=@{Texture=$plan.Assets.day.Path};flags=@{Texture=$true;Sprites=$true}}
        @{head='bundle.txt';active='bepack';source=@{Graph=$graph;CookCache="$root/cook"};flags=@{Sprites=$true}}
        @{head='audio.txt';active='beaudio';source=@{Audio=$plan.Assets.cues.Path};flags=@{Audio=$true}}
    )
    foreach ($i in 1..5) {
        $case = $cases[$i-1]
        $kind = "BE$i"
        $channel = if ($i -eq 4) { 'bundle' } else { 'player' }
        $publish = "$PSScriptRoot/publish-$channel.ps1"
        $update = "$PSScriptRoot/update-$channel.ps1"
        $source = $case.source
        $ours = if ($i -eq 4) { @{Project=$project;CookCache="$root/cook"} } else { $source + @{ApplicationId=$a} }
        $cache = "$root/cache-$kind"
        $flags = $case.flags + @{PublicKey=$der;Cache=$cache}
        $record = if ($i -eq 4) { "$cache/bundle/accepted.be4" } else { "$cache/accepted.be$i" }
        $active = "$cache/active.$($case.active)"
        $head = "$root/ours/$($case.head)"
        $null = & $publish @ours -Signer $signer -Version 1 -OutDir "$root/ours"
        $digest = Check-Head $head $kind 1 $a
        $null = & $update @flags -SourceDir "$root/ours" -ApplicationId $a
        $before = (Digest $record) + (Digest $active)
        $original = Digest $head
        if ($i -eq 4) {
            $result = & $publish @ours -Signer $signer -Version 2 -OutDir "$root/ours" -SkipUnchanged
            if ($result[-1] -cne "Unchanged BE4:$digest" -or (Digest $head) -cne $original) { throw 'Unexpected new head' }
            Reject { & $publish @ours -ApplicationId $b -Signer $signer -Version 2 -OutDir "$root/ours" } 'parameter set|参数集'
        }
        foreach ($other in $b,'') {
            $params = if ($other) { @{ApplicationId=$other} } else { @{} }
            $ver = if ($other) { 90 } else { 91 }
            $outside = "$root/other-$ver"
            $badHead = "$outside/$($case.head)"
            if ($i -eq 4 -and !$other) {
                # A real publisher cannot issue an unscoped BPK3. Simulate a
                # misconfigured old signer over the exact same catalog hash.
                $body = "BE4:${ver}:$digest"
                $sig = $signer.SignData([Text.Encoding]::ASCII.GetBytes($body),[HashAlgorithmName]::SHA256,[DSASignatureFormat]::IeeeP1363FixedFieldConcatenation)
                [void][IO.Directory]::CreateDirectory($outside)
                [IO.File]::WriteAllText($badHead,$body+':'+[Convert]::ToBase64String($sig))
            } else {
                $mode = if ($i -eq 4) { @{GameSpeed=1} } else { @{} }
                $null = & $publish @source @params @mode -Signer $signer -Version $ver -OutDir $outside
            }
            if ((Check-Head $badHead $kind $ver $other) -cne $digest) { throw "Unexpected asset difference: $kind" }
            $indexOnly = [IO.Directory]::CreateDirectory("$root/index-$ver").FullName
            Copy-Item -LiteralPath $badHead -Destination $indexOnly
            Reject { & $update @flags -ApplicationId $a -SourceDir $indexOnly } 'signature rejected'
            Reject { & $update @flags @params -Offline } 'signature rejected'
            $fresh = $flags.Clone()
            $fresh.Cache = "$root/new-$kind-$ver"
            Reject { & $update @fresh @params -SourceDir "$root/ours" } 'signature rejected'
            $attempt = $source + $params
            if ($i -eq 4) { $attempt.SkipUnchanged=$true }
            Reject { & $publish @attempt -Signer $signer -Version 99 -OutDir "$root/ours" } 'Release key mismatch'
            if ((Digest $head) -cne $original -or (Digest $record)+(Digest $active) -cne $before) { throw "$kind changed on refusal" }
        }
        foreach ($bad in '', 'ORG.example.first', 'org.example.first:', 'aux.example.first', ('org.example.'+('a'*33))) {
            Reject { & $publish @source -ApplicationId $bad -Signer $signer -Version 3 -OutDir "$root/ours" } 'applicationId'
            Reject { & $update @flags -ApplicationId $bad -Offline } 'applicationId'
        }
        $null = & $publish @ours -Signer $signer -Version 2 -OutDir "$root/ours"
        if ((Check-Head $head $kind 2 $a) -cne $digest) { throw 'Unexpected new payload' }
        $null = & $update @flags -ApplicationId $a -SourceDir "$root/ours"
        $hash = Digest $active
        [IO.File]::Delete($active)
        $result = & $update @flags -ApplicationId $a -Offline
        if ($result -cnotlike "$kind active version=2 *" -or (Digest $active) -cne $hash) { throw "Recovery failed for $kind" }
        "$kind verified and restored: $digest"
    }
    $live = & "$PSScriptRoot/live-graph.ps1" -Project $project -MaxCommits 1 -CookCache "$root/cook"
    $session = ($live -clike 'profile=*').Substring(8)
    $read = @{PublicKey="$session/public.der";Cache="$session/BlackEngine/Player";Offline=$true;Sprites=$true}
    Reject { & "$PSScriptRoot/update-bundle.ps1" @read -ApplicationId $b } 'signature rejected'
    $null = & "$PSScriptRoot/update-bundle.ps1" @read -ApplicationId $a
    $copy = [IO.Directory]::CreateDirectory("$root/redirected").FullName
    foreach ($name in 'blackengine.project.json','player.settings.json','game.settings.json') {
        Copy-Item -LiteralPath "$project/$name" -Destination $copy
    }
    $linkType = if ($IsWindows) { 'Junction' } else { 'SymbolicLink' }
    $null = New-Item -ItemType $linkType -Path "$copy/assets" -Target "$project/assets"
    Reject { & "$PSScriptRoot/publish-bundle.ps1" -Project $copy -Signer $signer -Version 3 -OutDir "$root/ours" } 'Linked project graph'
    Reject { & "$PSScriptRoot/live-graph.ps1" -Project $copy -MaxCommits 1 } 'Linked project graph'
    [IO.Directory]::Delete("$copy/assets",$false)
    $metadata = Get-Content -Raw -LiteralPath "$copy/blackengine.project.json" | ConvertFrom-Json
    $metadata.graph = '../game/assets/game.graph.json'
    $metadata | ConvertTo-Json | Set-Content -LiteralPath "$copy/blackengine.project.json"
    Reject { & "$PSScriptRoot/publish-bundle.ps1" -Project $copy -Signer $signer -Version 3 -OutDir "$root/ours" } 'Invalid project graph path'
    "PASS BEP1: $rejects rejections; BE1..5 publication, immutable head on refusal, valid v2, offline repair, Live. $root"
} finally {
    $public.Dispose()
    $signer.Dispose()
}
