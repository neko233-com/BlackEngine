#requires -Version 7.5
# Cross-check the real publisher with the installed updater. Unreachable
# assets fill the catalog without downloading unselected textures.
using namespace System.Security.Cryptography
param([string]$Updater = "$env:LOCALAPPDATA/BlackEngine Player/update-bundle.ps1")
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$work = [IO.Directory]::CreateTempSubdirectory('be-catalog-').FullName
$feed = "$work/feed"
$public = "$work/public.der"
$key = [ECDsa]::Create([ECCurve+NamedCurves]::nistP256)
function Write-TestRelease([int]$Version,[string]$Text) {
    $bytes = [Text.Encoding]::ASCII.GetBytes($Text)
    $hash = [Convert]::ToHexStringLower([SHA256]::HashData($bytes))
    $message = 'BE4:{0}:{1}' -f $Version,$hash
    $sig = $key.SignData([Text.Encoding]::ASCII.GetBytes($message),[HashAlgorithmName]::SHA256,
        [DSASignatureFormat]::IeeeP1363FixedFieldConcatenation)
    [IO.File]::WriteAllBytes("$feed/$hash.becat",$bytes)
    [IO.File]::WriteAllText("$feed/bundle.txt",$message+':'+[Convert]::ToBase64String($sig))
}
try {
    "updater=$((Get-FileHash -LiteralPath $Updater).Hash)"
    [IO.File]::WriteAllBytes($public,$key.ExportSubjectPublicKeyInfo())
    $graph = "$PSScriptRoot/../../assets/player.graph.json"
    & "$PSScriptRoot/../publish-bundle.ps1" -Graph $graph -Signer $key -Version 1 -OutDir $feed -CookCache "$work/cook"
    foreach ($group in 'main','quiet','night') {
        $result = & $Updater -PublicKey $public -SourceDir $feed -AssetGroup $group -Cache "$work/$group"
        $pack = [IO.File]::ReadAllBytes("$work/$group/active.bepack")
        $tint = [Convert]::ToHexString($pack,20,3)
        $sound = [BitConverter]::ToUInt32($pack,16)
        $count = @(Get-ChildItem -File "$work/$group/bundle/chunks").Count
        $expectedTint = if ($group -eq 'night') { '3B91FF' } else { 'F45B40' }
        if (($group -eq 'quiet') -ne ($sound -eq 0) -or $count -ne (3+[int]($sound -gt 0)) -or
            $tint -ne $expectedTint) { throw "Wrong closure: $group" }
        "$group tint=$tint audio=$sound chunks=$count $result"
    }
    $catalog = Get-Content -Raw -Path "$feed/*.becat"
    $hash = [Convert]::ToHexStringLower([SHA256]::HashData([byte[]]::new(262144)))
    $blocks = (@($hash)*64) -join ','
    $n = 0
    while ($catalog.Length -lt 262144-4300) {
        $catalog += [char]10 + "A:bulk$($n):BE3:16777216:$blocks"
        ++$n
    }
    while ($catalog.Length -lt 262144-41) {
        $catalog += [char]10 + 'P:' + ("pad$n").PadRight(20,'_') + ':quiet'
        ++$n
    }
    $catalog += [char]10 + 'P:' + ('z'*(262144-$catalog.Length-9)) + ':quiet'
    if ($catalog.Length -ne 262144) { throw 'Bad boundary fixture' }
    Write-TestRelease 2 $catalog
    $params = @{ PublicKey=$public; AssetGroup='quiet'; Cache="$work/quiet" }
    $upgrade = & $Updater @params -SourceDir $feed
    $active = "$work/quiet/active.bepack"
    $accepted = "$work/quiet/bundle/accepted.be4"
    $before = (Get-FileHash $active).Hash
    $floor = (Get-FileHash $accepted).Hash
    # Simulate interruption after the signed commit and before activation.
    [IO.File]::WriteAllBytes($active,[byte[]]::new(24))
    $restored = & $Updater @params -Offline
    if ($upgrade -notmatch 'version=2 fetched=0 reused=3' -or $restored -notmatch 'version=2 fetched=0 reused=3' -or
        (Get-FileHash $active).Hash -ne $before) { throw 'Could not restore maximal accepted record' }
    # Rename one unselected ID so this is otherwise a valid 262145-byte graph.
    Write-TestRelease 3 ($catalog.Replace('A:bulk0:','A:bulk0x:'))
    $rejected = $false
    try { & $Updater @params -SourceDir $feed }
    catch { if ($_.Exception.Message -notmatch 'Oversized file') { throw }; $rejected=$true }
    if (!$rejected -or (Get-FileHash $active).Hash -ne $before -or (Get-FileHash $accepted).Hash -ne $floor) {
        throw 'Oversized candidate replaced the previous generation'
    }
    "PASS BPK2: bytes=262144 accepted=$((Get-Item $accepted).Length) offline=$restored; bytes=262145 rejected"
} finally {
    $key.Dispose()
    $item = Get-Item -LiteralPath $work
    if ($item.Parent.FullName -ne [IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetTempPath()) -or
        !$item.Name.StartsWith('be-catalog-') -or $item.LinkType) { throw 'Unexpected test directory' }
    Remove-Item -LiteralPath $item.FullName -Recurse -Force
}
