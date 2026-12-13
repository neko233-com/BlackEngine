#requires -Version 7.5
using namespace System.Security.Cryptography
# No installation, persistent key, user cache or running Player needed.
param()
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$tools=(Get-Item "$PSScriptRoot/..").FullName
$run=[IO.Directory]::CreateDirectory("$tools/../build/particle-settings-update/$([guid]::NewGuid().ToString('N'))").FullName
$game="$run/测试 game"
$feed="$run/feed"
$cache="$run/cache"
$active="$cache/active.bepack"
$accepted="$cache/bundle/accepted.be4"
$id='org.example.fxsettings'
$updater="$tools/update-bundle.ps1"
$ascii=[Text.Encoding]::ASCII
$reader=@{ Cache=$cache; PublicKey="$run/public.der"; ApplicationId=$id; Bucket=0 }
$rejected=[Collections.Generic.List[string]]::new()
function Expect([bool]$Ok,[string]$Why) { if (!$Ok) { throw $Why } }
function Sum([string]$File) { (Get-FileHash -LiteralPath $File).Hash }
function Reject([scriptblock]$Test,[string]$ErrorPattern,[string]$Label) {
    $saved=Sum $accepted
    $current=Sum $active
    try { $null=& $Test }
    catch {
        if ($_.Exception.Message -cnotmatch $ErrorPattern) { throw }
        Expect ((Sum $accepted) -ceq $saved -and (Sum $active) -ceq $current) "Rejection displaced good cache: $Label"
        $rejected.Add($Label)
        return
    }
    throw "Expected rejection: $Label"
}
function Catalog-Text {
    $hash=[IO.File]::ReadAllText("$feed/bundle.txt").Split(':')[2]
    return [IO.File]::ReadAllText("$feed/$hash.becat")
}
function Sign-Fixture([int]$Version,[string]$Header,[string]$Domain=$id) {
    # Re-sign even malformed headers, so a bad signature cannot mask a parser failure.
    $bytes=$ascii.GetBytes($Header+[char]10+$rows)
    $hash=[Convert]::ToHexStringLower([SHA256]::HashData($bytes))
    $body='BE4:{0}:{1}' -f $Version,$hash
    $message=if ($Domain) { 'BEP1:'+$Domain+':'+$body } else { $body }
    $sig=$key.SignData($ascii.GetBytes($message),[HashAlgorithmName]::SHA256,[DSASignatureFormat]::IeeeP1363FixedFieldConcatenation)
    [IO.File]::WriteAllBytes("$feed/$hash.becat",$bytes)
    [IO.File]::WriteAllText("$feed/bundle.txt",$body+':'+[Convert]::ToBase64String($sig))
}
function Check-Pack([int]$Version,[int]$Speed,[string]$Words='') {
    $bytes=[IO.File]::ReadAllBytes($active)
    $magic=if ($Words) { 'BEP4' } elseif ($Speed) { 'BEP3' } else { 'BEP2' }
    Expect ($ascii.GetString($bytes,0,4) -ceq $magic -and [BitConverter]::ToInt32($bytes,4) -eq $Version -and
        $bytes[23] -eq $Speed) "Incorrect $magic header for v$Version"
    $offset=24
    if ($Words) {
        $decoded=for ($i=0;$i -lt 10;++$i) { [BitConverter]::ToInt32($bytes,24+$i*4) }
        Expect (($decoded -join ':') -ceq $Words) "Incorrect signed LE32 particle header at v$Version"
        $offset=64
    }
    $n=$bytes.Length-32
    $sha=[SHA256]::Create()
    try {
        Expect ([Convert]::ToHexString($sha.ComputeHash($bytes,0,$n)) -ceq [Convert]::ToHexString($bytes,$n,32)) "Invalid checksum v$Version"
        return [Convert]::ToHexString($sha.ComputeHash($bytes,8,15))+[Convert]::ToHexString($sha.ComputeHash($bytes,$offset,$n-$offset))
    } finally { $sha.Dispose() }
}
"Testing Windows BPK4 in $run"
$null=& "$tools/templates.ps1" -Action Create -Id demo2d -ScenePreset gameplay -Project $game -ApplicationId $id
$key=[ECDsa]::Create([ECCurve+NamedCurves]::nistP256)
try {
    [IO.File]::WriteAllBytes($reader.PublicKey,$key.ExportSubjectPublicKeyInfo())
    $release=@{ Project=$game; Signer=$key; OutDir=$feed; CookCache="$run/cook" }
    $null=& "$tools/publish-bundle.ps1" @release -Version 1
    $header,$rows=(Catalog-Text).Split([char]10,2)
    Expect ($header -ceq 'BPK3:10000:main:1') 'Missing particle asset did not publish BPK3'
    $null=& $updater @reader -SourceDir $feed -Sprites
    $base=Check-Pack 1 1
    $prefix='BPK4:10000:main:4:'
    $high='1:1:2147483646:4096:3600:3600:1000000:1000000:1000000:16777215'
    $low='0:0:1:1:1:1:-1000000:-1000000:-1000000:0'
    Sign-Fixture 2 ($prefix+$high)
    Reject { & $updater @reader -SourceDir $feed -Sprites } 'requires compiled particle support' 'stripped binary'
    $reuse=& $updater @reader -SourceDir $feed -Sprites -Particles
    Expect ($reuse -match 'fetched=0 reused=[1-9]\d* bytes=0' -and (Check-Pack 2 4 $high) -ceq $base) 'Settings changed resource bytes'
    Reject { & $updater @reader -Offline -Sprites } 'requires compiled particle support' 'offline stripped'
    Reject { & $updater @reader -SourceDir $feed } 'requires compiled particle support' 'same version stripped'
    $previous=Sum $active
    [IO.File]::WriteAllBytes($active,[byte[]]@(1,2))
    $null=& $updater @reader -Offline -Sprites -Particles
    Expect ((Sum $active) -ceq $previous) 'Offline recovery did not reproduce the exact BEP4'
    $record=[IO.File]::ReadAllText($accepted)
    try {
        [IO.File]::WriteAllText($accepted,$record.Replace($high,$low))
        Reject { & $updater @reader -Offline -Particles } 'catalog digest' 'tampered offline header'
    } finally { [IO.File]::WriteAllText($accepted,$record) }

    $minimum=$low.Split(':')
    $maximum=$high.Split(':')
    for ($i=0; $i -lt 10; ++$i) {
        foreach ($token in @(([long]$minimum[$i]-1),([long]$maximum[$i]+1),('0'+$maximum[$i]),'-0','+1','','99999999999999')) {
            $parts=$maximum.Clone()
            $parts[$i]=$token
            Sign-Fixture 3 ($prefix+($parts -join ':'))
            Reject { & $updater @reader -SourceDir $feed -Particles } 'Invalid BPK4 particle value' "field[$i]=$token"
        }
    }
    foreach ($bad in @(($prefix+$high+':1'), ($prefix+$high.Substring(2)), ('BPK4:10000:main:04:'+$high),
                       ('BPK4:10000:main:5:'+$high), ('BPK4:01000:main:1:'+$high), ('BPK4:10001:main:1:'+$high),
                       ('BPK4:10000:absent:1:'+$high))) {
        Sign-Fixture 3 $bad
        Reject { & $updater @reader -SourceDir $feed -Particles } 'Invalid' $bad
    }
    Sign-Fixture 3 ($prefix+$high) ''
    Reject { & $updater -Cache "$run/unscoped" -PublicKey $reader.PublicKey -SourceDir $feed -Particles } 'Invalid BPK4 game header' 'unscoped BPK4'
    Sign-Fixture 3 ($prefix+$high) 'org.example.other'
    Reject { & $updater @reader -SourceDir $feed -Particles } 'signature rejected' 'cross-project'
    Sign-Fixture 2 ($prefix+$low)
    Reject { & $updater @reader -SourceDir $feed -Particles } 'Stale or conflicting' 'same version conflict'
    Sign-Fixture 3 ($prefix+$low)
    Reject { & $updater @reader -SourceDir $feed -Sprites -Particles } 'sprites require Canvas' 'sprite world disabled'
    $null=& $updater @reader -SourceDir $feed
    Expect ((Check-Pack 3 4 $low) -ceq $base) 'Lower bounds or upgrade to stripped binary failed'
    $world='1:0:233:96:100:24:-1500:1600:0:16711935'
    Sign-Fixture 4 ($prefix+$world)
    Reject { & $updater @reader -SourceDir $feed -Sprites -Particles } 'sprites require Canvas' 'sprite world enabled'
    $null=& $updater @reader -SourceDir $feed -Particles
    Expect ((Check-Pack 4 4 $world) -ceq $base) 'World-space round trip failed'
    Sign-Fixture 5 'BPK2:10000:main'
    $null=& $updater @reader -SourceDir $feed
    Expect ((Check-Pack 5 0) -ceq $base) 'BPK2 fallback failed'

    # Publisher / updater interoperability; no fixture header rewriting.
    foreach ($version in 6,7,8) {
        $file="$game/assets/particles.json"
        if ($version -eq 8) { [IO.File]::Delete($file) }
        else {
            $settings=[ordered]@{ format='blackengine.particles/1'; enabled=($version -eq 6); canvas=$true; seed=233; count=48
                life=48; interval=24; x=-7; y=1000; z=0; rgb='FF00ff' }
            [IO.File]::WriteAllText($file,($settings | ConvertTo-Json -Compress))
        }
        $null=& "$tools/publish-bundle.ps1" @release -Version $version
        $words=if ($version -eq 8) { '' } else { ([int]$settings.enabled).ToString()+':1:233:48:48:24:-7:1000:0:16711935' }
        $expected=if ($words) { 'BPK4:10000:main:1:'+$words } else { $header }
        Expect ((Catalog-Text) -ceq ($expected+[char]10+$rows)) "Unexpected signed release v$version"
        $result=& $updater @reader -SourceDir $feed -Sprites -Particles:($version -eq 6)
        Expect ($result -match 'fetched=0 .*bytes=0' -and (Check-Pack $version 1 $words) -ceq $base) "Unexpected v$version pack"
    }
    [ordered]@{ settingsOnly=$reuse; offlineExact=$true; legacy='BPK2,BPK3'; signedReleases=8; rejected=$rejected.Count; cases=$rejected } |
        ConvertTo-Json -Depth 3 | Set-Content -LiteralPath "$run/result.json"
    "PASS Windows BPK4/BEP4: $reuse, rejected=$($rejected.Count), offline + legacy; $run/result.json"
} finally { $key.Dispose() }
