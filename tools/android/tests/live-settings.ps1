# Development-only feed. Every bad head below is correctly signed for the installed package.
function Publish-LiveSettings {
    $assets = [IO.Directory]::CreateDirectory("$fixture/assets").FullName
    Copy-Item -LiteralPath $spriteScene -Destination $assets
    foreach ($file in 'player.audio.json','sprites.png','sprites-night.png') {
        Copy-Item -LiteralPath "$Project/assets/$file" -Destination $assets
    }
    $nightGraph = Get-Content -Raw -LiteralPath $graph | ConvertFrom-Json
    $nightGraph.default = 'night'
    $nightGraph | ConvertTo-Json -Depth 12 | Set-Content "$assets/night.graph.json" -Encoding utf8NoBOM
    $catalogs = @{}
    foreach ($version in 1..4) {
        $options = @{ Signer=$signer; ApplicationId=$package; OutDir=$feed; Version=$version }
        if ($version -lt 4) { $options.GameSpeed = @(1,3,4)[$version-1] }
        $options.Graph = $version -lt 3 ? $graph : "$assets/night.graph.json"
        & "$root/tools/publish-bundle.ps1" -CookCache "$fixture/cache" @options
        Copy-Item "$feed/bundle.txt" "$fixture/v$version.txt"
        $digest = [IO.File]::ReadAllText("$feed/bundle.txt").Split(':')[2]
        $catalogs[$version] = [IO.File]::ReadAllText("$feed/$digest.becat")
    }
    if ($catalogs[1].Replace('BPK3:10000:main:1','BPK3:10000:main:3') -cne $catalogs[2]) {
        throw 'v2 must change speed only'
    }
    $badSpeed = $catalogs[1].Replace('BPK3:10000:main:1','BPK3:10000:main:03')
    $missing = $catalogs[3] -creplace '(A:dusk:BE3:\d+:)[a-f0-9]{64}', ('${1}' + '0' * 64)
    if ($missing -ceq $catalogs[3] -or $badSpeed -ceq $catalogs[1]) { throw 'Invalid test vectors' }
    foreach ($version in 90,91) {
        $bytes = [Text.Encoding]::ASCII.GetBytes(($version -eq 90 ? $badSpeed : $missing))
        $digest = [Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($bytes))
        [IO.File]::WriteAllBytes("$feed/$digest.becat",$bytes)
        $message = "BE4:$($version):$digest"
        $payload = [Text.Encoding]::ASCII.GetBytes("BEP1:$($package):$message")
        $signature = $signer.SignData($payload,[Security.Cryptography.HashAlgorithmName]::SHA256,
            [Security.Cryptography.DSASignatureFormat]::IeeeP1363FixedFieldConcatenation)
        [IO.File]::WriteAllText("$fixture/v$version.txt",$message + ':' + [Convert]::ToBase64String($signature))
    }
}

function Assert-Rate([int]$Version,[int]$Speed,[int]$Effective) {
    Wait-Log "Wang rate v$Version "
    $line = Device logcat -d "--pid=$appPid" -s 'BlackEngine:I' |
        Select-String "Wang rate v$Version speed=$Speed before=(\d+) steps=(\d+) after=(\d+)" |
        Select-Object -First 1
    if (!$line) { throw "Missing rate v$Version" }
    $g = $line.Matches[0].Groups
    $before = [int]$g[1].Value
    $steps = [int]$g[2].Value
    $after = [int]$g[3].Value
    if ($steps -lt 1 -or $after-$before -ne $steps*$Effective) { throw "Wrong game rate: $line" }
    return [pscustomobject]@{ process=$appPid;version=$Version;speed=$Speed;before=$before;steps=$steps;after=$after }
}

function Test-LiveSettings {
    Invoke-TestInput tap ([int]($w*.965)) ([int]($h*.045))
    Wait-Log 'Wang game v0 .*buttons=128 x=64\.0 '
    Send-Root 1
    $v1 = Assert-Rate 1 1 1
    Capture day
    Send-Root 90
    Wait-Log 'BE4 rejected update: IllegalArgumentException: invalid gameplay speed or scope'
    Send-Root 91
    Wait-Log 'BE4 transfer v91 .*group=night'
    Capture retained
    Send-Root 2
    $v2 = Assert-Rate 2 3 3
    Wait-Log 'BE4 transfer v2 reused=[1-9]\d* fetched=0 group=main'
    Capture faster
    Send-Root 3
    $v3 = Assert-Rate 3 4 4
    Wait-Log 'BE4 active v3 .*group=night layers=1 speed=4'
    Capture night
    if ($v1.after -ge $v2.before -or $v2.after -ge $v3.before -or (Device shell pidof $package) -ne $appPid) {
        throw 'Gameplay state or process restarted at activation'
    }
    Send-Root 1
    Wait-Log 'BE4 rejected update: SecurityException: stale or conflicting root'
    $lines = Device logcat -d "--pid=$appPid" -s 'BlackEngine:I'
    $lines | Set-Content "$out/live.log" -Encoding utf8NoBOM
    if ($lines -match 'BE4 (active v9|transfer v90)' -or $lines -match 'Wang tuning v9') { throw 'Bad catalog accepted' }
    Device shell mv $remote "$remote.offline"
    Restart-TestPlayer
    # Restart-TestPlayer assigns script scope. Do not shadow the new PID in this function.
    Wait-Log 'BE4 restored v3'
    Wait-Log 'BE4 rejected update: FileNotFoundException'
    $cold = Assert-Rate 3 4 4
    Wait-Log 'frames=120 avgCpuUs='
    Capture offline
    $lines = Device logcat -d "--pid=$appPid" -s 'BlackEngine:I'
    $lines | Set-Content "$out/offline.log" -Encoding utf8NoBOM
    if ($cold.before -ne 0 -or $lines -match 'Wang rate v0 ' -or $cold.process -eq $v3.process) {
        throw 'Cold start simulated before restoring v3 or reused old gameplay'
    }
    Device shell mv "$remote.offline" $remote
    Send-Root 4
    Wait-Log 'BE4 active v4 .*group=night layers=1 speed=0'
    $reset = Assert-Rate 4 0 2
    if ($reset.before -le $cold.after) { throw 'BPK2 reset the session instead of just the speed' }
    Capture default
    Device logcat -d "--pid=$appPid" -s 'BlackEngine:I' | Set-Content "$out/default.log" -Encoding utf8NoBOM
    $v1,$v2,$v3,$cold,$reset | ConvertTo-Json | Set-Content "$out/rates.json"
    $samples = foreach ($label in 'day','retained','faster','night','offline','default') { Scene-Pixels $label }
    $samples | ConvertTo-Json | Set-Content "$out/pixels.json"
    foreach ($sample in $samples[0..2]) {
        if ($sample.teal -lt 150 -or $sample.teal -le $sample.purple) { throw "Expected retained day atlas in $($sample.name)" }
    }
    foreach ($sample in $samples[3..5]) {
        if ($sample.purple -lt 150 -or $sample.purple -le $sample.teal) { throw "Expected new night atlas in $($sample.name)" }
    }
    'Android BPK3: rate 1, reject 03 and missing chunk, rate 3 without fetching, night 4, stale, offline 4, BPK2 compiled 2 passed'
}
