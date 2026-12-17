#requires -Version 7.5
using namespace System.Security.Cryptography
param([switch]$AppleExport)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=[IO.Directory]::CreateDirectory("$PSScriptRoot/../build/game-settings/$([guid]::NewGuid().ToString('N'))").FullName
$project="$root/测试 Game"
$id='org.example.settings'
$file="$project/game.settings.json"
$feed="$root/feed"
$cache="$root/follow"
$pub="$PSScriptRoot/publish-bundle.ps1"
$get="$PSScriptRoot/update-bundle.ps1"
$rejections=0
function Expect([bool]$Condition,[string]$Label) { if (!$Condition) { throw $Label } }
function Reject([scriptblock]$Test,[string]$Pattern) {
    try { $null=& $Test } catch {
        if ($_.Exception.Message -notmatch $Pattern) { throw }
        $script:rejections++
        return
    }
    throw "Not rejected: $Pattern"
}
function Save([int]$Speed,[int]$Palette,[string]$Title='Test') {
    $data=[ordered]@{format='be.game/1';title=$Title;speed=$Speed;palette=$Palette;width=1920;height=1080}
    [IO.File]::WriteAllText("$file.tmp",($data | ConvertTo-Json))
    [IO.File]::Move("$file.tmp",$file,$true)
}
function Hash($Path) { (Get-FileHash -LiteralPath $Path).Hash }
function CatalogText {
    $hash=[IO.File]::ReadAllText("$feed/bundle.txt").Split(':')[2]
    return [IO.File]::ReadAllText("$feed/$hash.becat")
}
function Fixture($Header,[switch]$Unscoped) {
    $ascii=[Text.Encoding]::ASCII
    $bytes=$ascii.GetBytes($Header+[char]10+$rows)
    $hash=[Convert]::ToHexStringLower([SHA256]::HashData($bytes))
    $body="BE4:99:$hash"
    $msg=if ($Unscoped) { $body } else { 'BEP1:'+$id+':'+$body }
    $sig=$key.SignData($ascii.GetBytes($msg),[HashAlgorithmName]::SHA256,[DSASignatureFormat]::IeeeP1363FixedFieldConcatenation)
    [IO.File]::WriteAllBytes("$bad/$hash.becat",$bytes)
    [IO.File]::WriteAllText("$bad/bundle.txt",$body+':'+[Convert]::ToBase64String($sig))
}
function Pack($Dir,[int]$Version,[int]$Speed) {
    $bytes=[IO.File]::ReadAllBytes("$Dir/active.bepack")
    $magic=if ($Speed) { 'BEP3' } else { 'BEP2' }
    Expect ([Text.Encoding]::ASCII.GetString($bytes,0,4) -ceq $magic -and [BitConverter]::ToInt32($bytes,4) -eq $Version -and
        $bytes[23] -eq $Speed) "Wrong pack $Dir expected version=$Version speed=$Speed"
    $n=$bytes.Length-32
    $sha=[SHA256]::Create()
    try {
        Expect ([Convert]::ToHexString($sha.ComputeHash($bytes,0,$n)) -ceq [Convert]::ToHexString($bytes,$n,32)) 'Pack checksum'
        return [Convert]::ToHexString($sha.ComputeHash($bytes,24,$n-24))
    } finally { $sha.Dispose() }
}
function Check-Archive([string]$Group,[string]$Texture) {
    $out="$root/ios-$Group"
    $null=& "$PSScriptRoot/player.ps1" ios -Project $project -OutDir $out -Bundle -PublicKey "$root/public.der" -UpdateUrl 'https://example.invalid/v1' -AssetGroup $Group
    $zip=[IO.Compression.ZipFile]::OpenRead("$out/BlackEngine-iOS.zip")
    try {
        $reader=[IO.StreamReader]::new($zip.GetEntry('Player/updates.json').Open())
        try { $settings=$reader.ReadToEnd() | ConvertFrom-Json } finally { $reader.Dispose() }
        Expect ($settings.assetGroup -ceq $Group -and $settings.bundle) 'Implicit palette pinned the update feed'
        $stream=$zip.GetEntry('Player/default.betex').Open()
        try { Expect ([Convert]::ToHexString([SHA256]::HashData($stream)) -ceq $Texture) 'Wrong embedded palette' }
        finally { $stream.Dispose() }
    } finally { $zip.Dispose() }
}
function Wait-Run([string]$Pattern) {
    $deadline=[DateTime]::UtcNow.AddSeconds(60)
    do {
        $finished=$worker.State -notin 'NotStarted','Running'
        if ((Receive-Job $worker -Keep) -match $Pattern) { return }
        if ($finished) { break }
        Start-Sleep -Milliseconds 80
    } while ([DateTime]::UtcNow -lt $deadline)
    Receive-Job $worker -Keep
    throw "Live did not report $Pattern in $log"
}
function Check-Watcher {
    Save 1 0
    $session=[guid]::NewGuid()
    $folder="$PSScriptRoot/../build/graph-preview/$($session.ToString('N'))"
    $log="$root/live.log"
    $worker=Start-ThreadJob -ArgumentList $PSScriptRoot,$project,$session,$root -ScriptBlock {
        param($tools,$game,$session,$output)
        $ErrorActionPreference='Stop'
        & "$tools/live-graph.ps1" -Project $game -Session $session -CookCache "$output/cook" -MaxCommits 3 3>&1 |
            ForEach-Object { "$_" }
    }
    try {
        Wait-Run 'committed=1 '
        $liveCache="$folder/BlackEngine/Player"
        $day=Pack $liveCache 1 1
        Save 5 1
        Wait-Run 'Keeping last preview'
        Expect ((Pack $liveCache 1 1) -ceq $day) 'Invalid save replaced v1'
        Save 4 0
        Wait-Run 'committed=2 elapsedMs=[0-9]+ speed=4 group=main'
        Expect ((Pack $liveCache 2 4) -ceq $day) 'Speed-only change touched payloads'
        Save 4 0 'Renamed'
        Wait-Run 'Unchanged BE4:'
        Save 2 1
        Wait-Run 'committed=3 elapsedMs=[0-9]+ speed=2 group=night'
        $null=Wait-Job $worker -Timeout 15
        Expect ($worker.State -eq 'Completed') 'Live session did not finish'
        Expect ((Pack $liveCache 3 2) -cne $day) 'Live did not follow night'
        $null=& $get -Offline -ApplicationId $id -PublicKey "$folder/public.der" -Cache $liveCache -Sprites
        Expect ([bool]((Receive-Job $worker -Keep) -like 'BE4 active version=2 fetched=0 *')) 'Speed fetched chunks'
    } finally {
        Stop-Job $worker
        Receive-Job $worker -ErrorAction Continue *> $log
        Remove-Job $worker
    }
}
"Testing $root"
$null=& "$PSScriptRoot/templates.ps1" -Action Create -Id demo2d -ScenePreset gameplay -Project $project -ApplicationId $id
$graph="$project/assets/game.graph.json"
$bad=[IO.Directory]::CreateDirectory("$root/invalid").FullName
$key=[ECDsa]::Create([ECCurve+NamedCurves]::nistP256)
try {
    [IO.File]::WriteAllBytes("$root/public.der",$key.ExportSubjectPublicKeyInfo())
    $release=@{Signer=$key;OutDir=$feed;CookCache="$root/cook"}
    $reader=@{ApplicationId=$id;PublicKey="$root/public.der";Sprites=$true}
    $null=& $pub @release -Version 1 -Project $project
    $header,$rows=(CatalogText).Split([char]10,2)
    Expect ($header -ceq 'BPK3:10000:main:1') 'Unexpected v1 header'
    $null=& $get @reader -SourceDir $feed -Cache $cache
    $day=Pack $cache 1 1
    $before=Hash "$cache/bundle/accepted.be4"
    foreach ($prefix in 'BPK3:10000:main','BPK3:10000:main:','BPK3:10000:main:0','BPK3:10000:main:5',
            'BPK3:10000:main:01','BPK3:10000:main:+1','BPK3:10000:main:1:2','BPK3:10000:main:2 ',
            'BPK3:10001:main:3','BPK3:01000:main:2','BPK3:10000:missing:1','BPK3:10000:common:2','BPK2:10000:main:3') {
        Fixture $prefix
        Reject { & $get @reader -SourceDir $bad -Cache $cache } 'Invalid'
        Expect ((Hash "$cache/bundle/accepted.be4") -ceq $before -and (Pack $cache 1 1) -ceq $day) "Damaged release on $prefix"
    }
    Fixture $header -Unscoped
    Reject { & $get -SourceDir $bad -Cache "$root/unbound" -PublicKey "$root/public.der" } 'Invalid BPK3'
    Reject { & $pub @release -Version 2 -Graph $graph -GameSpeed 3 } 'requires ApplicationId'
    $head=Hash "$feed/bundle.txt"
    Save 0 0
    Reject { & $pub @release -Version 2 -Project $project } 'Invalid game.settings'
    Save 3 2
    Reject { & $pub @release -Version 2 -Project $project } 'Invalid game.settings'
    Expect ((Hash "$feed/bundle.txt") -ceq $head) 'Invalid settings replaced the head'
    Save 4 0
    & $pub @release -Version 2 -Project $project -SkipUnchanged
    $result=& $get @reader -SourceDir $feed -Cache $cache
    Expect ($result -like 'BE4 active version=2 fetched=0 *' -and (Pack $cache 2 4) -ceq $day) 'Speed only changed payloads'
    Save 2 1
    $info=& "$PSScriptRoot/templates.ps1" -Action Info -Project $project | ConvertFrom-Json
    Expect ($info.speed -eq 2 -and $info.palette -eq 1 -and $info.group -ceq 'night' -and $info.assets.texture -ceq 'dusk') 'Stale agent project info'
    & $pub @release -Version 3 -Project $project -SkipUnchanged
    Expect ((CatalogText) -ceq ('BPK3:10000:night:2'+[char]10+$rows)) 'Catalog changed outside header'
    Copy-Item "$feed/bundle.txt","$feed/*.becat" -Destination $bad
    Reject { & $get @reader -SourceDir $bad -Cache $cache } 'bechunk'
    Expect ((Pack $cache 2 4) -ceq $day) 'Incomplete feed advanced the live version'
    & $get @reader -SourceDir $feed -Cache $cache
    & $get @reader -SourceDir $feed -Cache "$root/pin" -AssetGroup main
    $night=Pack $cache 3 2
    Expect ($night -cne $day -and (Pack "$root/pin" 3 2) -ceq $day) 'Pinned and automatic selection disagree'
    [IO.File]::Delete("$cache/active.bepack")
    & $get @reader -Offline -Cache $cache
    Expect ((Pack $cache 3 2) -ceq $night) 'Offline did not restore settings'
    if ($AppleExport) {
        $plan=& "$PSScriptRoot/cook-graph.ps1" -Graph $graph -Cache "$root/cook"
        Check-Archive '' (Hash $plan.Assets.dusk.Path)
        Check-Archive 'main' (Hash $plan.Assets.day.Path)
    }
    & $pub @release -Version 4 -Graph $graph -ApplicationId $id
    & $get @reader -SourceDir $feed -Cache $cache
    Expect ((Pack $cache 4 0) -ceq $day) 'BPK2 did not restore compiled speed'
    Check-Watcher
    "PASS settings: $rejections rejections; speed only, missing chunk, palette follow/override, offline, BPK2 reset, Live v1..3 and recovery. Apple export=$AppleExport. $root"
} finally { $key.Dispose() }
