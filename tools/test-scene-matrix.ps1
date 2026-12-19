#requires -Version 7.5
param(
    [ValidateRange(0,131071)][int]$Seed=233,
    [ValidateRange(0,131071)][int]$Start=0,
    [ValidateRange(1,131072)][int]$Count=131072
)
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath("$PSScriptRoot/..")
if ($Start+$Count -gt 131072) { throw 'Start + Count exceeds the permutation period' }
. "$PSScriptRoot/wang.ps1"
$w=Get-Wang
$out=[IO.Directory]::CreateDirectory("$root/build/scene-matrix/$([guid]::NewGuid().ToString('N'))").FullName
"Scene matrix: $out"
$src="$root/tests/SceneMatrix.wang"
$assetPath="$root/assets/player.scene.json"
Push-Location $root
try {
    & $w build-bin $src --backend native --no-plugins -o "$out/bin"
    if ($LASTEXITCODE) { throw 'Native scene harness build failed' }
    $exe=(Get-Item (Join-Path "$out/bin" (Get-BeExecutableName 'blackengine'))).FullName
    # Preserve decimal literals across the release CLI native JSON integer path.
    $a=gc assets/player.scene.json -Raw|ConvertFrom-Json
    function Decimal([double]$x){$x.ToString('R',[Globalization.CultureInfo]::InvariantCulture)}
    foreach($n in $a.nodes){ $n.position=@($n.position|%{Decimal $_}); $n.scale=@($n.scale|%{Decimal $_}); if($null -ne $n.yaw){$n.yaw=Decimal $n.yaw} }
    $a.camera.eye=@($a.camera.eye|%{Decimal $_})
    $a.camera.target=@($a.camera.target|%{Decimal $_})
    $a.sun.direction=@($a.sun.direction|%{Decimal $_})
    $a.camera.fov=Decimal $a.camera.fov
    $a.sun.intensity=Decimal $a.sun.intensity
    $a.sun.ambient=Decimal $a.sun.ambient
    $asset=$a|ConvertTo-Json -Depth 8 -Compress
    if ($a.format -cne 'be.scene/1' -or ($a.nodes.mesh -join ',') -cne 'plane,cube,pyramid,cube') {
        throw 'Review the reference asset and independent topology checks'
    }
    $vertices=6,36,18,36
    $seen=[Collections.Generic.HashSet[int]]::new()
    $summaries=[Collections.Generic.List[object]]::new()
    $time=[Diagnostics.Stopwatch]::StartNew()
    Set-Location -LiteralPath $out
    function Set-Case([int]$First,[int]$Length) {
        [IO.File]::WriteAllText("$out/matrix.input","$First $Length $Seed`n$asset")
    }
    $probe=[Math]::Min($Count,8)
    Set-Case $Start $probe
    $interpreted=& $w run $src
    if ($LASTEXITCODE) {throw 'Interpreter probe failed'}
    $native=& $exe
    if ($LASTEXITCODE -or $native -cne $interpreted) {throw 'Native probe mismatch'}
    "Both backends: $native"
    $total=0L
    for ($first=$Start;$first -lt $Start+$Count;$first+=1024) {
        $end=[Math]::Min($first+1024,$Start+$Count)
        $sum=0L
        $n=0
        for ($i=$first;$i -lt $end;$i++) {
            $k=[int](($i*40503L+$Seed)%131072)
            if (!$seen.Add($k)) {throw "Duplicate input $k"}
            $sum+=$k
            $n+=$vertices[$k%4]
        }
        Set-Case $first ($end-$first)
        $result=& $exe
        if ($LASTEXITCODE -or $result -cne "PASS $first $end $n $sum") {
            throw "Rejected shard [$first,$end): $result. Re-run with -Seed $Seed -Start $first -Count $($end-$first)"
        }
        $total+=$n
        $summaries.Add([ordered]@{first=$first;endExclusive=$end;keySum=$sum;vertices=$n})
    }
    $time.Stop()
    if ($seen.Count -ne $Count) {throw 'Missing input'}
    $report=[ordered]@{
        format='be.scene-matrix/1';seed=$Seed;first=$Start;distinctCases=$seen.Count
        vertices=$total;interpreterOverlap=$probe;elapsedMs=$time.ElapsedMilliseconds
        assetSha256=(Get-FileHash $assetPath).Hash;sourceSha256=(Get-FileHash $src).Hash
        executableSha256=(Get-FileHash $exe).Hash;compilerSha256=(Get-FileHash $w).Hash
        shards=$summaries
    }
    $report|ConvertTo-Json -Depth 6|Set-Content -LiteralPath "$out/summary.json"
    "PASS $Count distinct scene codec + BE2 samples; $total emitted vertices; $probe overlapping interpreter checks; $($time.ElapsedMilliseconds) ms"
} finally { Pop-Location }
