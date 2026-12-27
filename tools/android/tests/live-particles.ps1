# Dot-sourced only by verify-mumu-particles.ps1 -Live. Operate exclusively
# on its disposable project, signing key, package and foreground PID.
function New-ParticleFeed([string]$ApplicationId,$Signer) {
    $feed="$out/feed"
    $opt=@{Graph="$project/assets/game.graph.json";Signer=$Signer;GameSpeed=1;Version=5;ApplicationId=$ApplicationId;OutDir=$feed;CookCache="$out/cache"}
    & "$root/tools/publish-bundle.ps1" @opt
    $digest=[IO.File]::ReadAllText("$feed/bundle.txt").Split(':')[2]
    $base=[IO.File]::ReadAllText("$feed/$digest.becat")
    if (!$base.StartsWith("BPK3:10000:main:1" + [char]10)) { throw 'Legacy fallback fixture is not BPK3' }
    [IO.File]::Move("$feed/bundle.txt","$out/v5.txt")
    # Independent wire vectors, including deliberately invalid but correctly
    # signed settings. Every release refers to the same BE4 chunk data.
    $rows=$base.Substring($base.IndexOf([char]10))
    $values='1:1:234:48:48:24:0:1000:0:16758861'
    $versions=@{
        1="1:$values"; 2="2:$values"; 3='1:0:1:234:48:48:24:0:1000:0:16758861'; 4="1:$values"
        90="4:$values".Replace(':24:0:',':24:-0:'); 91="4:$values".Replace('1:1:234','1:0:234')
    }
    foreach ($version in $versions.Keys) {
        $body=[Text.Encoding]::ASCII.GetBytes("BPK4:10000:main:$($versions[$version])$rows")
        $hash=[Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($body))
        [IO.File]::WriteAllBytes("$feed/$hash.becat",$body)
        $message="BE4:$($version):$hash"
        $payload=[Text.Encoding]::ASCII.GetBytes("BEP1:$($ApplicationId):$message")
        $sig=$Signer.SignData($payload,[Security.Cryptography.HashAlgorithmName]::SHA256,
            [Security.Cryptography.DSASignatureFormat]::IeeeP1363FixedFieldConcatenation)
        [IO.File]::WriteAllText("$out/v$version.txt",$message + ':' + [Convert]::ToBase64String($sig))
    }
}

function Assert-Probe {
    Assert-MuMu
    if ((Device shell pidof $package) -ne $appPid -or !(Foreground $component)) { throw 'Probe restarted or lost focus' }
}

function Read-Probe([string]$Pattern) {
    $deadline=[datetime]::UtcNow.AddSeconds(16)
    do {
        Assert-Probe
        $log=@(Device logcat -d "--pid=$appPid" -s 'BlackEngine:I')
        $start=$log | Select-String -SimpleMatch "Android identity package=$package " | Select-Object -Last 1
        if ($start) {
            $current=$log[($start.LineNumber-1)..($log.Count-1)]
            $current | Set-Content -LiteralPath "$out/live-$appPid.log" -Encoding utf8NoBOM
            if ($current -cmatch 'BE4 active v9[01] |preparation failed|Vulkan error|VkResult=') { throw 'Unexpected activation or GPU failure' }
            $match=$current -cmatch $Pattern | Select-Object -Last 1
            if ($match) { return $match }
        }
        Start-Sleep -Milliseconds 400
    } while ([datetime]::UtcNow -lt $deadline)
    throw "Missing update event $Pattern in $out/live-$appPid.log"
}

function Send-Probe([int]$Version) {
    Assert-Probe
    $null=Device push "$out/v$Version.txt" "$remote/head"
    $null=Device shell mv "$remote/head" "$remote/bundle.txt"
}

function Confirm-Emitter([int]$Version,[int]$Space,[bool]$Retained,[int]$Speed) {
    $null=Read-Probe "BE4 active v$Version .*speed=$Speed$"
    $tuning=Read-Probe "VFX tuning v$Version "
    if ($tuning -cnotmatch "space=$Space retained=$($Retained.ToString().ToLowerInvariant()) tick=(\d+) hash=(\d+) steps=(\d+) ") {
        throw "Unexpected emitter transaction: $tuning"
    }
    $initial=[int]$Matches[1]
    $steps=[int]$Matches[3]
    if (($initial -gt 0) -ne $Retained) { throw "Unexpected particle clock: $tuning" }
    $pixels=Read-Probe "VFX update v$Version "
    if ($pixels -cnotmatch 'tick=(\d+) active=(\d+) canvas=([01]) hash=(\d+) before=(\w+) after=(\w+) changed=(\d+) ') {
        throw "Bad update readback: $pixels"
    }
    $tick=[int]$Matches[1]
    $changed=[int]$Matches[7]
    $ref=$Version -eq 5 ? $hashes : $replacement
    if ($Space) {
        if ($tick -lt 8 -or $tick -lt $initial -or $tick -ge $ref.Count -or $ref[$tick] -cne $Matches[4] -or
            [int]$Matches[2] -lt 1 -or [bool][int]$Matches[3] -ne ($Space -eq 2) -or
            $Matches[5] -ceq $Matches[6] -or $changed -lt 2) { throw "Wrong live particle pixels/hash: $pixels" }
    } elseif ($changed -or $Matches[5] -cne $Matches[6] -or [int]$Matches[2]) { throw 'Disabled emitter drew pixels' }
    return [ordered]@{version=$Version;pid=$appPid;space=$Space;steps=$steps;retained=$Retained;initial=$initial;tick=$tick;changed=$changed}
}

function Test-ParticleFeed {
    Assert-Probe
    $remote="/sdcard/Android/data/$package/files/feed"
    $null=Device push "$out/feed" $remote
    Send-Probe 1
    if (!$case.enabled) {
        $null=Read-Probe 'BE4 rejected update: IllegalArgumentException: particle module unavailable'
        Send-Probe 3
        $null=Read-Probe 'BE4 active v3 .*speed=1$'
        if (Select-String -LiteralPath "$out/live-$appPid.log" -Pattern 'BE4 (transfer|active) v1 |VFX ') {
            throw 'A stripped player allowed an enabled BPK4 emitter'
        }
        $result.strippedVerified=$true
        return
    }
    $first=Confirm-Emitter 1 2 $false 1
    Send-Probe 90
    $null=Read-Probe 'BE4 rejected update: IllegalArgumentException: particle integer'
    if ($case.sprites) {
        Send-Probe 91
        $null=Read-Probe 'BE4 rejected update: IllegalArgumentException: sprite particle space'
    }
    Send-Probe 2
    $second=Confirm-Emitter 2 2 $true 2
    $null=Read-Probe 'BE4 transfer v2 reused=[1-9]\d* fetched=0 '
    Send-Probe 3
    $off=Confirm-Emitter 3 0 $false 1
    Send-Probe 4
    $on=Confirm-Emitter 4 2 $false 1
    if ($first.steps -ge $second.steps -or $second.steps -ge $off.steps -or $off.steps -ge $on.steps) {
        throw 'Gameplay restarted during settings refresh'
    }
    Assert-Probe
    $null=Device shell mv "$remote/bundle.txt" "$remote/offline"
    Check-Installed
    $null=Device shell am force-stop $package
    Wait-Home
    $null=Device shell am start -W -n $component --ez beProbe true --ez beLiveParticles true
    $appPid=Device shell pidof $package
    if ($appPid -cnotmatch '^\d+$' -or $appPid -eq $on.pid) { throw 'Expected cold process' }
    $null=Read-Probe 'BE4 restored v4'
    $null=Read-Probe 'BE4 rejected update: FileNotFoundException'
    $cold=Confirm-Emitter 4 2 $false 1
    Send-Probe 5
    $legacy=Confirm-Emitter 5 ($case.sprites ? 2 : 1) $false 1
    if ($cold.steps -ne 0 -or $legacy.steps -le $cold.steps) { throw 'Unexpected gameplay cold restore or BPK3 reset' }
    $result.liveUpdates=@($first,$second,$off,$on,$cold,$legacy)
}
