#requires -Version 7.7
using namespace System.Security.Cryptography
param()
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$engine = Split-Path -Parent $PSScriptRoot
. "$engine/scripts/guard.ps1"

$run = New-BeRunCache
$signer = [ECDsa]::Create([ECCurve+NamedCurves]::nistP256)
$otherKey = [ECDsa]::Create([ECCurve+NamedCurves]::nistP256)
$checker = [ECDsa]::Create($signer.ExportParameters($false))
$ascii = [Text.Encoding]::ASCII
$a = 'com.blackengine.presentationfirst'
$b = 'com.blackengine.presentationother'
$channel = 'qa'
$edition = 'assets/镜头/main.cinematic.json'
$post = '{"format":"be.post/1","enabled":true,"brightness":-12,"contrast":290,"saturation":180,"vignette_strength":32,"vignette_radius":140,"bloom_threshold":190,"bloom_strength":48,"tonemap":true}'
$publish = Join-Path $PSScriptRoot 'publish-presentation.ps1'

function Set-Identity([string]$ApplicationId) {
    [IO.File]::WriteAllText("$project/player.settings.json",'{"format":"be.player/1","applicationId":"' + $ApplicationId + '","version":"1.0.0","build":1}')
}

function Get-Sha([byte[]]$Data) {
    return [Convert]::ToHexStringLower([SHA256]::HashData($Data))
}

function Reject([scriptblock]$Run, [string]$Match) {
    try { $null = & $Run }
    catch {
        if ($_.Exception.Message -notmatch $Match) { throw }
        $script:rejections += 1
        return
    }
    throw "Expected rejection: $Match"
}

function Read-Release([int]$Revision) {
    $wire = [IO.File]::ReadAllText($index,$ascii)
    $parts = $wire.Split(':')
    if ($parts.Length -ne 10 -or $parts[0] -cne 'BEPRES1' -or $parts[1] -cne $channel -or $parts[2] -cne "$Revision") {
        throw 'Bad presentation release identity'
    }
    $body = $parts[0..8] -join ':'
    $sig = [Convert]::FromBase64String($parts[9])
    if ($sig.Length -ne 64 -or [Convert]::ToBase64String($sig) -cne $parts[9]) { throw 'Bad presentation signature encoding' }
    $good = "BEP1:${a}:$body"
    foreach ($scope in $good,"BEP1:${b}:$body",$body,($good.Replace(":${channel}:",':other:'))) {
        $authentic = $checker.VerifyData($ascii.GetBytes($scope),$sig,[HashAlgorithmName]::SHA256,[DSASignatureFormat]::IeeeP1363FixedFieldConcatenation)
        if ($authentic -ne ($scope -ceq $good)) { throw 'Bad presentation signature domain' }
    }
    $sources = @($edition,'assets/镜头/main.director.json','assets/post.json')
    for ($i = 0; $i -lt $sources.Count; $i++) {
        $data = [IO.File]::ReadAllBytes((Join-Path $project $sources[$i]))
        $hash = Get-Sha $data
        $at = 3 + 2 * $i
        if ($parts[$at] -cne "$($data.Length)" -or $parts[$at+1] -cne $hash -or
            (Get-Sha ([IO.File]::ReadAllBytes("$feed/$hash.bepres"))) -cne $hash) { throw 'Presentation content binding mismatch' }
    }
    return $parts
}

$rejections = 0
try {
    $project = (New-Item -ItemType Directory -Path "$($run.FullName)/项目").FullName
    $assets = [IO.Directory]::CreateDirectory("$project/assets/镜头").FullName
    $feed = [IO.Directory]::CreateDirectory("$($run.FullName)/feed").FullName
    $index = "$feed/presentation.txt"
    [IO.File]::WriteAllText("$project/blackengine.project.json",'{"format":"blackengine.project/1"}')
    [IO.File]::WriteAllText("$project/game.settings.json",'{"format":"be.game/1","title":"演出更新","speed":1,"palette":0}')
    Set-Identity $a
    foreach ($name in 'main.cinematic.json','main.director.json') {
        Copy-Item -LiteralPath "$engine/examples/cinematic-lessons/signal-pursuit/$name" -Destination "$assets/$name"
    }
    $postPath = "$project/assets/post.json"
    [IO.File]::WriteAllText($postPath,$post)
    [IO.File]::WriteAllText("$feed/bundle.txt",'existing BE4 index')
    $argsForPublish = @{Project=$project;Timeline=$edition;Signer=$signer;OutDir=$feed;Channel=$channel}
    $first = & $publish @argsForPublish -Version 1 | ConvertFrom-Json
    if (!$first.ok -or $first.revision -ne 1 -or $first.applicationId -cne $a) { throw 'Bad initial release report' }
    $one = Read-Release 1
    $incumbent = [IO.File]::ReadAllText($index,$ascii)
    Reject { & $publish @argsForPublish -Version 1 } 'version must increase'
    Reject { & $publish @argsForPublish -Version 2 -Channel 'other' } 'channel does not match'
    Reject { & $publish @argsForPublish -Version 2 -Signer $otherKey } 'signature does not match'
    Set-Identity $b
    Reject { & $publish @argsForPublish -Version 2 } 'signature does not match'
    Set-Identity $a
    Reject { & $publish @argsForPublish -Version 2 -Timeline 'assets/../main.cinematic.json' } 'Invalid presentation asset path'
    [IO.File]::WriteAllText($postPath,'{"format":"be.post/1","enabled":true}')
    Reject { & $publish @argsForPublish -Version 2 } 'presentation|post|exit code'
    [IO.File]::WriteAllText($postPath,$post)
    $directorBytes = [IO.File]::ReadAllBytes("$assets/main.director.json")
    [IO.File]::WriteAllText("$assets/main.director.json",'{"format":"be.director/1","entry":"missing","beats":[]}')
    Reject { & $publish @argsForPublish -Version 2 } 'director|exit code'
    [IO.File]::WriteAllBytes("$assets/main.director.json",$directorBytes)
    $corrupt = "$feed/$($one[4]).bepres"
    [IO.File]::WriteAllText($corrupt,'wrong')
    Reject { & $publish @argsForPublish -Version 2 } 'Corrupt presentation object'
    [IO.File]::WriteAllBytes($corrupt,[IO.File]::ReadAllBytes((Join-Path $project $edition)))
    if ([IO.File]::ReadAllText($index,$ascii) -cne $incumbent) { throw 'Failed release rewrote the incumbent' }
    [IO.File]::WriteAllText($postPath,$post.Replace('"enabled":true','"enabled":false'))
    $null = & $publish @argsForPublish -Version 2
    $two = Read-Release 2
    if ($one[4] -cne $two[4] -or $one[6] -cne $two[6] -or $one[8] -ceq $two[8] -or
        [IO.File]::ReadAllText("$feed/bundle.txt") -cne 'existing BE4 index' -or
        @(Get-ChildItem -LiteralPath $feed -Filter '*.bepres').Count -ne 4) { throw 'Unexpected presentation update object set' }
    [ordered]@{ok=$true;revisions=2;rejections=$rejections;immutableObjects=4;existingBE4Preserved=$true} | ConvertTo-Json -Compress
} finally {
    $checker.Dispose()
    $otherKey.Dispose()
    $signer.Dispose()
    Close-BeRunCache $run
}
