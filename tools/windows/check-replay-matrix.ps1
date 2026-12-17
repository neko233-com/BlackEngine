#requires -Version 7.5
# Offline oracle for the pinned demo3d gameplay preset. Do not use Wang's
# simulation, host input mapping or reported positions to derive expectations.
param(
    [Parameter(Mandatory)][string]$Path,
    [ValidateRange(0,131071)][int]$Start=0,
    [ValidateRange(1,131072)][int]$Count=131072,
    [switch]$NegativeTests
)
$ErrorActionPreference='Stop'
if ($Start+$Count -gt 131072) { throw 'Replay interval exceeds one permutation' }
if (![BitConverter]::IsLittleEndian) { throw 'Little-endian host required' }
$clock=[Diagnostics.Stopwatch]::StartNew()
$file=[IO.File]::Open((Get-Item -LiteralPath $Path).FullName,'Open','Read','Read')
try {
    if ($file.Length -ne 96*$Count) { throw "Expected $Count complete 96-byte replay records, got $($file.Length) bytes" }
    $bytes=[byte[]]::new(96*$Count)
    $file.ReadExactly($bytes,0,$bytes.Length)
} finally { $file.Dispose() }

function Test-Replay([byte[]]$Bytes,[int]$Count,[switch]$RequireVariation) {
    if ($Bytes.Length -ne 96*$Count) { throw 'Incomplete replay record' }
    # Three 5-bit motion groups; upper two bits only change orbit and pickup.
    # Cache the trajectory once per distinct path, not once per rendering mode.
    $dx=[int[]]@(8,8,0,-8,-8,-8,0,8) # D DS S AS A AW W DW
    $dz=[int[]]@(0,8,8,8,0,-8,-8,-8)
    $duration=[int[]]@(1,4,7,8)
    $orbit=[int[]]@(0,-1,1,0)
    $phases=[int[]]::new(32768)
    $xs=[int[]]::new(32768)
    $zs=[int[]]::new(32768)
    $hits=[int[]]::new(32768)
    $when=[int[]]::new(32768)
    $targets=[int[]]::new(3)
    $keys=[Collections.Generic.HashSet[uint32]]::new()
    $pixels=[Collections.Generic.HashSet[uint32]]::new()
    $poses=[Collections.Generic.HashSet[long]]::new()
    $observed=[Collections.Generic.Dictionary[string,uint64]]::new([StringComparer]::Ordinal)
    $validated=[Collections.Generic.Dictionary[string,long]]::new([StringComparer]::Ordinal)
    $firstRepeat=-1
    $paths=$pickups=0
    $minCoverage=320*240
    $maxCoverage=0
    $expected=[double[]]@(
        0,0,0,3, 0,0,0,0,
        2.2,0.55,0,0, -2.2,0.55,0.8,0, 0,0.55,-2.4,0
    )
    for ($i=0;$i -lt $Count;$i++) {
        $case=$Start+$i
        $offset=96*$i
        $key=[int](($case*40503L+233)%131072)
        if ([BitConverter]::ToUInt32($bytes,$offset) -ne $key -or !$keys.Add($key)) { throw "Wrong or duplicate replay key at case $case, expected $key" }
        $pathIndex=$key -band 32767
        $mode=$key -shr 15
        if (!$phases[$pathIndex]) {
            $paths++
            $x=$z=$ticks=$hit=0
            for ($g=0;$g -lt 3;$g++) {
                $bits=($pathIndex -shr (5*$g)) -band 31
                $move=$bits -band 7
                $end=$ticks+$duration[$bits -shr 3]
                # Centimetres, exactly 8 per axis per tick. Even 24 straight steps
                # cannot reach the 310 cm clamp. Test each post-step position.
                while ($ticks -lt $end) {
                    $ticks++
                    $x+=$dx[$move]
                    $z+=$dz[$move]
                    # First possible contact is tick 16. At most 8 steps remain,
                    # shorter than the gap between any two pickup circles.
                    if ($ticks -lt 16 -or $hit) { continue }
                    if (($x-220)*($x-220)+$z*$z -lt 9025) { $hit=1 }
                    elseif (($x+220)*($x+220)+($z-80)*($z-80) -lt 9025) { $hit=2 }
                    elseif ($x*$x+($z+240)*($z+240) -lt 9025) { $hit=3 }
                    if ($hit) { $when[$pathIndex]=$ticks }
                }
            }
            $phases[$pathIndex]=$ticks
            $xs[$pathIndex]=$x
            $zs[$pathIndex]=$z
            $hits[$pathIndex]=$hit
        }

        $ticks=$phases[$pathIndex]
        if ([BitConverter]::ToUInt32($bytes,$offset+4) -ne $ticks) { throw "Wrong phase at case $case key $key, expected $ticks" }
        $hit=if ($mode) { $hits[$pathIndex] } else { 0 }
        $takenAt=0
        if ($hit) {
            $takenAt=$when[$pathIndex]
            $targets[$hit-1]++
            $pickups++
        }
        # Count poses by their exact generating tuple, independently of RGB
        # hashes. Different inputs can reach identical poses or identical images.
        $pose=($ticks*3+$orbit[$mode]+1)*385L+$xs[$pathIndex]+192
        $pose=($pose*385+$zs[$pathIndex]+192)*4+$hit
        $pose=$pose*25+$takenAt
        [void]$poses.Add($pose)

        # The phase and all 20 float32 bit patterns are the actual GPU input.
        # Round-off around zero can yield multiple encodings for one exact
        # pose. Compare like with like, without rounding the input bytes.
        $raw=[Convert]::ToHexString($bytes,$offset+4,84)
        $pair=[BitConverter]::ToUInt64($bytes,$offset+88)
        if (!$observed.TryAdd($raw,$pair)) {
            if ($firstRepeat -lt 0) { $firstRepeat=$case }
            if ($observed[$raw] -ne $pair) { throw "Inconsistent RGB hash or coverage for repeated pose at case $case" }
            # Reuse the full comparison only after checking that this case's
            # independent expectation AND the observed bytes match exactly.
            if ($validated[$raw] -ne $pose) { throw "Wrong repeated pose at case $case key $key" }
        } else {
            $expected[0]=$orbit[$mode]*$ticks*1.6/60
            $expected[1]=$expected[2]=$expected[11]=$expected[15]=$expected[19]=0
            $expected[4]=$xs[$pathIndex]/100.0
            $expected[5]=0.55+0.07*[Math]::Sin($ticks/20.0)
            $expected[6]=$zs[$pathIndex]/100.0
            $expected[7]=0.35*[Math]::Sin($ticks*1.1/60)
            if ($hit) {
                $expected[1]=1
                $expected[2]=1.0-($ticks-$takenAt)/30.0
                $expected[7+4*$hit]=100
            }
            for ($j=0;$j -lt 20;$j++) {
                $actual=[BitConverter]::ToSingle($bytes,$offset+8+4*$j)
                if (![single]::IsFinite($actual) -or [Math]::Abs([double]$actual-$expected[$j]) -gt 0.000001) {
                    throw "Wrong pose[$j] at case $case key $key, got $actual expected $($expected[$j])"
                }
            }
            $validated.Add($raw,$pose)
        }
        [void]$pixels.Add([BitConverter]::ToUInt32($bytes,$offset+88))
        $covered=[BitConverter]::ToUInt32($bytes,$offset+92)
        if ($covered -lt 1 -or $covered -ge 320*240) { throw "Invalid 320x240 coverage $covered at case $case key $key" }
        $minCoverage=[Math]::Min($minCoverage,[int]$covered)
        $maxCoverage=[Math]::Max($maxCoverage,[int]$covered)
    }
    if ($RequireVariation -and $pixels.Count -le 1) { throw 'Constant RGB hash across replay matrix' }
    [pscustomobject]@{
        distinctKeys=$keys.Count; distinctPaths=$paths; distinctPoses=$poses.Count; distinctPixels=$pixels.Count
        distinctRawPoses=$observed.Count; repeatedPoseChecks=$Count-$observed.Count; firstRepeatedCase=$firstRepeat
        pickups=$pickups; targets=$targets; minCoverage=$minCoverage; maxCoverage=$maxCoverage
        elapsedMs=$clock.ElapsedMilliseconds
    }
}

$report=Test-Replay $bytes $Count -RequireVariation:($Count -eq 131072)
$n=0
if ($NegativeTests) {
    # Mutate private copies of actual GPU records, never the source. Each
    # rejection must indicate the intended check, not an unrelated error.
    $mutations=@(
        @{offset=-1; reason='Incomplete replay record'}
        @{offset=0;  value=[BitConverter]::ToUInt32($bytes,0) -bxor 1; reason='Wrong or duplicate replay key'}
        @{offset=4;  value=[BitConverter]::ToUInt32($bytes,4) -bxor 1; reason='Wrong phase'}
        @{offset=12; value=[single]2; reason='Wrong pose[1]'}
        @{offset=36; value=[single]::NaN; reason='Wrong pose[7]'}
        @{offset=84; value=[single]::PositiveInfinity; reason='Wrong pose[19]'}
        @{offset=92; value=0; reason='Invalid 320x240 coverage'}
        @{offset=92; value=76800; reason='Invalid 320x240 coverage'}
    )
    function Expect-Rejection([byte[]]$sample,[int]$length,[string]$reason,[switch]$RequireVariation) {
        try { $null=Test-Replay $sample $length -RequireVariation:$RequireVariation }
        catch {
            if (!$_.Exception.Message.StartsWith($reason,[StringComparison]::Ordinal)) { throw }
            return
        }
        throw "Accepted mutation: $reason"
    }
    foreach ($change in $mutations) {
        $sample=[byte[]]::new($change.offset -lt 0 ? 95 : 96)
        [Buffer]::BlockCopy($bytes,0,$sample,0,$sample.Length)
        if ($change.offset -ge 0) { [BitConverter]::GetBytes($change.value).CopyTo($sample,$change.offset) }
        Expect-Rejection $sample 1 $change.reason
        $n++
    }
    if ($Count -gt 1) {
        $sample=[byte[]]::new(192)
        [Buffer]::BlockCopy($bytes,0,$sample,0,192)
        [Buffer]::BlockCopy($bytes,88,$sample,184,8)
        Expect-Rejection $sample 2 'Constant RGB hash' -RequireVariation
        $n++
    }
    if ($report.firstRepeatedCase -ge 0) {
        $length=$report.firstRepeatedCase-$Start+1
        $sample=[byte[]]::new(96*$length)
        foreach ($channel in 88,92) {
            [Buffer]::BlockCopy($bytes,0,$sample,0,$sample.Length)
            $at=96*($length-1)+$channel
            $sample[$at]=$sample[$at] -bxor 1
            Expect-Rejection $sample $length 'Inconsistent RGB hash or coverage'
            $n++
        }
    }
}
$report | Add-Member -NotePropertyName negativeTests -NotePropertyValue $n -PassThru
