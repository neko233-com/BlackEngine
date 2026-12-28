#requires -Version 7.7
# BE4 versions are immutable. Each version retains a complete, independently
# usable feed so a delta may target any earlier release, including a delta.
function Get-ReleaseRoot {
    if($releaseScope){return "$root/build/updates/$($identity.applicationId)--$releaseScope"}
    "$root/build/updates/$($identity.applicationId)"
}
function Get-Releases {
    $dir=Get-ReleaseRoot
    if(![IO.Path]::Exists($dir)){return}
    Assert-Physical $dir $true
    foreach($folder in Get-ChildItem -LiteralPath $dir -Directory | Where-Object Name -CMatch '^[1-9][0-9]{0,9}$' | Sort-Object {[long]$_.Name} -Descending){
        $entry=Read-Data "$($folder.FullName)/release.json" 8KB | ConvertFrom-Json -AsHashtable -DateKind String
        if($entry.format -cne 'be.release/1' -or $entry.applicationId -cne $identity.applicationId -or
            [string]$entry.version -cne $folder.Name -or $entry.version -gt 2147483647){throw 'Invalid release history'}
        $entry
    }
}
function Test-Release($release,$signer){
    $dir="$(Get-ReleaseRoot)/$($release.version)/feed"
    $index=Read-Data "$dir/bundle.txt" 192
    if($index -cnotmatch '\A(BE4:([1-9][0-9]{0,9}):([0-9a-f]{64})):([A-Za-z0-9+/]{86}==)\z'){throw 'Invalid release index'}
    $digest=$Matches[3]
    $signed=[Text.Encoding]::ASCII.GetBytes("BEP1:$($identity.applicationId):$($Matches[1])")
    if([long]$Matches[2] -ne $release.version -or $digest -cne $release.catalog -or
        !$signer.VerifyData($signed,[Convert]::FromBase64String($Matches[4]),[Security.Cryptography.HashAlgorithmName]::SHA256,
        [Security.Cryptography.DSASignatureFormat]::IeeeP1363FixedFieldConcatenation)){throw 'Release signature or key mismatch'}
    $catalog=Read-Data "$dir/$digest.becat" 256KB
    if((Get-TextHash $catalog) -cne $digest){throw 'Damaged release catalog'}
    $set=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach($row in $catalog.Split("`n")){
        if(!$row.StartsWith('A:')){continue}
        foreach($hash in $row.Split(':')[-1].Split(',')){
            if($hash -cnotmatch '^[0-9a-f]{64}$'){throw 'Invalid chunk id'}
            if(!$set.Add($hash)){continue}
            $file="$dir/$hash.bechunk"
            Assert-Physical $file $false
            if([IO.FileInfo]::new($file).Length -gt 256KB -or (Get-FileHash -LiteralPath $file).Hash -ine $hash){throw "Damaged baseline chunk $hash"}
        }
    }
    if(!$set.Count){throw 'Empty baseline'}
    return ,$set
}
function New-Release([int]$Version,[int]$Baseline,[int]$Rollout,[switch]$Restore){
    if($Version -lt 1 -or $Baseline -lt 0 -or $Baseline -ge $Version -or $Rollout -lt 0 -or $Rollout -gt 10000){throw 'Invalid release version, baseline or rollout'}
    $key=$env:BLACKENGINE_FEED_PEM
    if(!$key){throw 'Set BLACKENGINE_FEED_PEM to an external P-256 signing key'}
    Assert-OutsideProject $key
    Assert-Physical $key $false
    $parent=Get-ReleaseRoot
    foreach($path in "$root/build","$root/build/updates",$parent){
        [void][IO.Directory]::CreateDirectory($path);Assert-Physical $path $true
    }
    $stage="$parent/.pending-$([guid]::NewGuid().ToString('N'))"
    $signer=[Security.Cryptography.ECDsa]::Create()
    $lock=$null
    try {
        if([IO.Path]::Exists("$parent/.lock")){Assert-Physical "$parent/.lock" $false}
        $lock=[IO.File]::Open("$parent/.lock",'OpenOrCreate','Write','None')
        $signer.ImportFromPem([IO.File]::ReadAllText($key))
        $history=@(Get-Releases)
        if($history.Count -and $Version -le $history[0].version){throw 'Release version must increase. Refresh history.'}
        $prior=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        if($history.Count){$prior=Test-Release $history[0] $signer}
        if($Baseline){
            $selected=$history | Where-Object version -EQ $Baseline
            if(!$selected){throw 'Unknown baseline version'}
            if($history[0].version -ne $Baseline){$prior=Test-Release $selected $signer}
        }else{$prior.Clear()}
        $feed="$stage/feed"
        $restoredFrom=0
        if($Restore){
            # Roll forward to a verified snapshot. Clients retain their
            # monotonic version floor. Never rewrite a historical root.
            if(!$Baseline){throw 'Choose a version to restore'}
            $restoredFrom=$Baseline
            $source="$parent/$Baseline/feed"
            [void][IO.Directory]::CreateDirectory($feed)
            foreach($hash in $prior){
                [IO.File]::Copy("$source/$hash.bechunk","$feed/$hash.bechunk")
                if((Get-FileHash "$feed/$hash.bechunk").Hash -ine $hash){throw 'Release changed during restore'}
            }
            $text=Read-Data "$source/$($selected.catalog).becat" 256KB
            if((Get-TextHash $text) -cne $selected.catalog -or $text -cnotmatch '^BPK[34]:[0-9]+:'){throw 'Unsupported release catalog'}
            $text=$text -creplace '^(BPK[34]):[0-9]+:',('$1:'+$Rollout+':')
            $catalog=Get-TextHash $text
            [IO.File]::WriteAllText("$feed/$catalog.becat",$text)
            $line="BE4:${Version}:$catalog"
            $domain="BEP1:$($identity.applicationId):$line"
            $sig=$signer.SignData([Text.Encoding]::ASCII.GetBytes($domain),[Security.Cryptography.HashAlgorithmName]::SHA256,
                [Security.Cryptography.DSASignatureFormat]::IeeeP1363FixedFieldConcatenation)
            [IO.File]::WriteAllText("$feed/bundle.txt",$line+':'+[Convert]::ToBase64String($sig))
            $Baseline=0;$prior.Clear()
        }else{
            & "$tools/publish-bundle.ps1" -Project $sourceProject -Signer $signer -Version $Version -Rollout $Rollout -OutDir $feed | Out-Null
        }
        [IO.File]::Delete("$feed/.publish.lock")
        $digest=[IO.File]::ReadAllText("$feed/bundle.txt").Split(':')[2]
        $leaf='feed'
        if($Baseline){
            $leaf='delta'
            [void][IO.Directory]::CreateDirectory("$stage/delta")
            foreach($name in 'bundle.txt',"$digest.becat"){[IO.File]::Copy("$feed/$name","$stage/delta/$name")}
        }
        $new=0;$reused=0;$bytes=0L;$saved=0L
        foreach($chunk in Get-ChildItem -LiteralPath $feed -File -Filter '*.bechunk'){
            if($prior.Contains($chunk.BaseName)){$reused++;$saved+=$chunk.Length;continue}
            $new++;$bytes+=$chunk.Length
            if($Baseline){[IO.File]::Copy($chunk.FullName,"$stage/delta/$($chunk.Name)")}
        }
        $release=[ordered]@{format='be.release/1';applicationId=$identity.applicationId;version=$Version;baseline=$Baseline;rollout=$Rollout
            restoredFrom=$restoredFrom;created=[DateTime]::UtcNow.ToString('yyyy-MM-dd HH:mm:ss');catalog=$digest;changed=$new;reused=$reused;bytes=$bytes;saved=$saved}
        if($receipt -and !$Restore){
            $release.snapshot=$receipt.snapshot
            $release.variant=$receipt.variant
            [IO.File]::WriteAllText("$stage/source.json",($receipt|ConvertTo-Json -Depth 4))
        }elseif($Restore -and $selected['snapshot']){
            $release.snapshot=$selected.snapshot;$release.variant=$selected.variant
        }
        [IO.File]::WriteAllText("$stage/release.json",($release | ConvertTo-Json -Compress))
        [IO.Directory]::Move($stage,"$parent/$Version")
        return @{output="$parent/$Version/$leaf";message="v$Version   +$new chunks   $reused reused   $bytes bytes";release=$release}
    } finally {
        $signer.Dispose()
        if([IO.Directory]::Exists($stage)){[IO.Directory]::Delete($stage,$true)}
        if($lock){$lock.Dispose()}
    }
}
