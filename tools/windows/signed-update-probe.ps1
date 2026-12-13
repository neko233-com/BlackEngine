# Loaded by test-project-install.ps1. Only the isolated test profile, feeds
# and ephemeral signing handle are used here. Never touch a user's cache.
function New-TestHead([string]$Unsigned,[string]$Id,[Security.Cryptography.ECDsa]$Key) {
    $plain=if ($Id) { "BEP1:${Id}:$Unsigned" } else { $Unsigned }
    $signature=$Key.SignData([Text.Encoding]::ASCII.GetBytes($plain),
        [Security.Cryptography.HashAlgorithmName]::SHA256,
        [Security.Cryptography.DSASignatureFormat]::IeeeP1363FixedFieldConcatenation)
    return $Unsigned+':'+[Convert]::ToBase64String($signature)
}
function Assert-DomainRejected([scriptblock]$Request,[string]$Reason) {
    try { & $Request }
    catch {
        if ($_.Exception.Message -cne $Reason) { throw }
        return
    }
    throw "Expected updater rejection: $Reason"
}
function Test-ProjectDomain($Game,[string]$Foreign,[Security.Cryptography.ECDsa]$Key) {
    $id=$Game.Info.applicationId
    $feed=$Game.Feed
    $source=@{ApplicationId=$id; OutDir=$feed; Version=1; Signer=$Key}
    $publisher="$root/tools/publish-player.ps1"
    & $publisher @source -Mesh "$run/scene.bemesh"
    & $publisher @source -Texture "$run/image.betex"
    & $publisher @source -Audio "$run/audio.beaudio"
    $channels=@(
        @{Head='manifest.txt';Active='active.rgb.txt';Flags=@{}}
        @{Head='scene.txt';Active='active.bemesh';Flags=@{Scene=$true}}
        @{Head='texture.txt';Active='active.betex';Flags=@{Texture=$true}}
        @{Head='bundle.txt';Active='active.bepack';Flags=@{AssetGroup='night';Bucket=0}}
        @{Head='audio.txt';Active='active.beaudio';Flags=@{Audio=$true}}
    )
    for ($kind=1;$kind -le 5;$kind++) {
        $ch=$channels[$kind-1]
        $flags=$ch.Flags
        $tool=if ($kind -eq 4) { 'update-bundle.ps1' } else { 'update-player.ps1' }
        $failure=if ($kind -eq 4) { 'BE4 signature rejected' } else { 'Signature rejected' }
        $installed="$($Game.Folder)/$tool"
        # BE1/BE4 were activated by the installed scripts without -Cache.
        # Additional channels use separate temporary test overrides.
        $cache=if ($kind -in 1,4) { $Game.Cache } else { "$run/$($Game.Name)-be$kind" }
        $target=@{Cache=$cache;PublicKey=$Game.Key}
        if ($kind -notin 1,4) { & $installed @flags @target -SourceDir $feed }
        $head="$feed/$($ch.Head)"
        $v1=[IO.File]::ReadAllText($head)
        $hash=$v1.Split(':')[2]
        $unsigned="BE${kind}:2:$hash"
        $active="$cache/$($ch.Active)"
        $record=if ($kind -eq 4) { "$cache/bundle/accepted.be4" } else { "$cache/accepted.be$kind" }
        $old=[IO.File]::ReadAllText($record)
        $live=(Get-FileHash -LiteralPath $active).Hash
        if (!$old.Contains($v1)) { throw "Missing BE$kind release 1" }
        foreach ($domain in $Foreign,'') {
            # Exactly the same unsigned wire bytes as the correct release 2.
            $head2=New-TestHead $unsigned $domain $Key
            [IO.File]::WriteAllText($head,$head2)
            Assert-DomainRejected { & $installed @flags @target -SourceDir $feed } $failure
            Assert-DomainRejected { & $installed @flags @target -SourceDir $feed -ApplicationId $domain } 'Installed applicationId mismatch'
            if ([IO.File]::ReadAllText($record) -cne $old -or (Get-FileHash -LiteralPath $active).Hash -ne $live) {
                throw "Rejected BE$kind release changed the active cache"
            }
            # Replace only the cached signature, not the pinned payload.
            # Force an offline verification with no access to a new release.
            try {
                $prior=New-TestHead "BE${kind}:1:$hash" $domain $Key
                [IO.File]::WriteAllText($record,$old.Replace($v1,$prior))
                Assert-DomainRejected { & $installed @flags @target -Offline } $failure
                if ((Get-FileHash -LiteralPath $active).Hash -ne $live) { throw 'Offline rejection changed active bytes' }
            } finally { [IO.File]::WriteAllText($record,$old) }
        }
        $valid=New-TestHead $unsigned $id $Key
        [IO.File]::WriteAllText($head,$valid)
        # Generic non-project sample may never accept a signed game release.
        Assert-DomainRejected {
            & "$root/tools/$tool" @flags -Cache "$run/sample-$($Game.Name)-be$kind" -PublicKey $Game.Key -SourceDir $feed
        } $failure
        # BEP2/BEP3 also store the release number and SHA-256 tail. With an
        # unchanged catalog, only these two fields should differ for v2.
        if ($kind -eq 4) {
            $pack=[IO.File]::ReadAllBytes($active)
            [BitConverter]::GetBytes([int]2).CopyTo($pack,4)
            $sha=[Security.Cryptography.SHA256]::Create()
            try { $sha.ComputeHash($pack,0,$pack.Length-32).CopyTo($pack,$pack.Length-32) }
            finally { $sha.Dispose() }
            $live=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($pack))
        }
        & $installed @flags @target -SourceDir $feed
        & $installed @flags @target -Offline
        if (![IO.File]::ReadAllText($record).Contains($valid) -or (Get-FileHash -LiteralPath $active).Hash -ne $live) {
            throw "Scoped BE$kind recovery failed"
        }
        $domainChecks.Add([ordered]@{
            id=$id; kind=$kind; sha256=$hash; foreignId=$Foreign; rejectedOnline=2; rejectedOffline=2
            rejectedOverrides=2; sampleRejected=$true; acceptedVersion=2; offline=$true
        })
    }
}
