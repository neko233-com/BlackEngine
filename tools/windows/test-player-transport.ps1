#requires -Version 7.5
using namespace System.IO.MemoryMappedFiles
# Test a trusted gameplay project built by tools/templates.ps1 -Action Build.
param([Parameter(Mandatory)][string]$Project,[switch]$Controls,[switch]$Performance,
      [ValidateSet('wgl','d3d12')][string]$GraphicsBackend='wgl',[switch]$RequireGpu)
$ErrorActionPreference='Stop'
if ($RequireGpu) { $Performance=$true }
$root=[IO.Path]::GetFullPath("$PSScriptRoot/../..")
. "$root/tools/wang.ps1"
$wang=Get-Wang
$project=(Get-Item -LiteralPath $Project).FullName
$app=& "$PSScriptRoot/check-profiles.ps1" -Project $project -GraphicsBackend $GraphicsBackend
$settings=Get-Content -Raw "$project/game.settings.json"|ConvertFrom-Json
$sprites=(Get-Content -Raw "$project/blackengine.project.json"|ConvertFrom-Json).template -ceq 'demo2d'
$exe="$project/build/player/Game.exe"
$dir=[IO.Directory]::CreateDirectory("$root/build/windows/transport-proof/"+[guid]::NewGuid().ToString('N')).FullName
$frameWidth,$frameHeight=if ($settings.width -lt $settings.height) {540,960} else {960,540}
$frame=[byte[]]::new($frameWidth*$frameHeight*4)
$metrics=[Collections.Generic.List[object]]::new()
$states=@{}
$Game=$true
. "$PSScriptRoot/read-frame.ps1"
function New-Game([switch]$Check) {
    $start=[Diagnostics.ProcessStartInfo]::new($exe)
    $start.UseShellExecute=$false
    $start.WindowStyle='Hidden'
    $start.CreateNoWindow=$true
    $start.Environment['LOCALAPPDATA']=$profiles
    if ($Check) {
        $start.ArgumentList.Add('--verify')
        $start.RedirectStandardInput=$true
        $start.RedirectStandardOutput=$true
        $start.RedirectStandardError=$true
    }
    foreach ($arg in '--player-id','p1','--profile-root',$profiles) { $start.ArgumentList.Add($arg) }
    return [Diagnostics.Process]::Start($start)
}
function Release-Child($Process) {
    if (!$Process.HasExited) { $Process.Kill(); $Process.WaitForExit() }
    $Process.Dispose()
}
function Assert-Performance($View,[long]$Presents) {
    # The test keeps a read-only reference through a graceful player exit.
    # After invalidation the final 256 slots must be stable, including wrap.
    $last=$View.ReadInt64(32)
    if ($View.ReadInt64(0) -ne 0 -or $last -lt 270 -or $last -ne $Presents) {
        throw "Invalid stream shutdown: latest=$last presents=$Presents"
    }
    $fx=& "$root/tools/read-particle-settings.ps1" -Project $project -Sprites:$sprites
    $expectedFlags=[int]($GraphicsBackend -eq 'd3d12')+2*[int]$sprites
    $post=& "$root/tools/read-post-settings.ps1" -Project $project
    if ($null -ne $post -and $post.enabled) { $expectedFlags+=8 }
    $stepped=$false
    $before=0
    $gpuSources=[Collections.Generic.HashSet[long]]::new()
    $gpuNs=[Collections.Generic.List[long]]::new()
    $minDelay=$maxDelay=$null
    for ($n=$last-255; $n -le $last; $n++) {
        $offset=64+(($n-1)%256)*128
        $row=[long[]]::new(16)
        if ($View.ReadArray[long]($offset,$row,0,16) -ne 16 -or $row[0] -ne $n -or $row[1] -le 0 -or
            $row[7] -le 0 -or $row[8] -ne 640 -or $row[9] -ne 360) {
            throw "Invalid sample at frame $n"
        }
        # A result may refer to a frame overwritten by shutdown, but not
        # one that was already overwritten when this row was published.
        $source=$row[14]
        $ns=$row[15]
        if ($source -or $ns) {
            if ($source -lt 1 -or $source -ge $n -or $source -lt ($n-255) -or $ns -lt 1 -or $ns -gt 60000000000L) {
                throw "Invalid GPU pair at frame ${n}: source=$source ns=$ns"
            }
            if (!$gpuSources.Add($source)) { throw "Duplicate GPU source $source at frame $n" }
            $gpuNs.Add($ns)
            $delay=$n-$source
            if ($null -eq $minDelay -or $delay -lt $minDelay) { $minDelay=$delay }
            if ($null -eq $maxDelay -or $delay -gt $maxDelay) { $maxDelay=$delay }
        }
        $total=0
        foreach ($i in 2..6) {
            if ($row[$i] -lt 0) { throw "Negative phase at frame $n" }
            $total+=$row[$i]
        }
        if ($total -le 0 -or $total -gt $row[1] -or $row[11] -le 0 -or
            ($row[11]%($sprites ? 6 : 3)) -ne 0) { throw "Invalid phases or geometry at frame $n" }
        if ($row[13] -eq 1) { $stepped=$true }
        elseif ($row[13] -ne 0 -or $stepped) { throw "Unexpected step at frame $n" }
        else { $before++ }
        # The optional fixture must have its entire first burst in view.
        $instances=($stepped -and $fx.enabled) ? $fx['count'] : 0
        $flags=$expectedFlags + 4*[int]($instances -and $fx.canvas)
        if ($row[10] -ne $flags -or $row[12] -ne $instances) {
            throw "Frame $n expected flags=$flags particles=$instances got flags=$($row[10]) particles=$($row[12])"
        }
    }
    if (!$before -or !$stepped) { throw 'Missing paused samples on either side of a single step' }
    $meanNs=$p95Ns=$null
    if ($gpuNs.Count) {
        $gpuNs.Sort()
        $meanNs=[math]::Round(($gpuNs | Measure-Object -Average).Average)
        $p95Ns=$gpuNs[[int][math]::Ceiling($gpuNs.Count*0.95)-1]
    }
    [ordered]@{frames=$last;checked=256;pausedBefore=$before;pausedAfter=256-$before;
        flags=$flags;mainVertices=$row[11];particleInstances=$instances;privateKiB=$row[7];
        graphicsBackend=$GraphicsBackend;gpuRequired=$RequireGpu.IsPresent;gpuSamples=$gpuNs.Count;
        gpuCoveragePercent=[math]::Round(100*$gpuNs.Count/256,2);gpuMeanNs=$meanNs;gpuP95Ns=$p95Ns;
        gpuMinDelayFrames=$minDelay;gpuMaxDelayFrames=$maxDelay} |
        ConvertTo-Json | Set-Content "$dir/performance.json"
    if ($RequireGpu -and $gpuNs.Count -lt [math]::Ceiling(256*0.80)) {
        throw "GPU coverage below 80% ($($gpuNs.Count)/256): $dir/performance.json"
    }
}
$modes=@('keys','steps','play')
# Opt in for default gameplay fixtures. Custom projects need not map D.
if ($Controls) {$modes+=@('blocked','restored')}
if ($Performance) {$modes+='performance'}
foreach ($mode in $modes) {
    $profiles=[IO.Directory]::CreateDirectory("$dir/$mode").FullName
    $proc=New-Game
    $mapping=$view=$null
    $name="Local\BlackEngine.Perf.1.$($proc.Id)"
    try {
        if ($Performance -and $mode -eq 'keys') {
            # Reserve the name before attachment; a player must leave it untouched.
            $mapping=[MemoryMappedFile]::CreateNew($name,32832)
            $view=$mapping.CreateViewAccessor()
            $view.Write(0,42L)
        }
        $hostStart=[Diagnostics.ProcessStartInfo]::new($wang)
        $hostStart.UseShellExecute=$false
        $hostStart.CreateNoWindow=$true
        $hostStart.RedirectStandardOutput=$true
        $hostStart.RedirectStandardError=$true
        foreach ($arg in 'run',"$PSScriptRoot/transport-host.wang",'--',"$($proc.Id)",$mode) { $hostStart.ArgumentList.Add($arg) }
        $owner=[Diagnostics.Process]::Start($hostStart)
        try {
            $stdout=$owner.StandardOutput.ReadToEndAsync()
            $stderr=$owner.StandardError.ReadToEndAsync()
            if ($mode -eq 'performance') {
                $wait=[Diagnostics.Stopwatch]::StartNew()
                while (!$owner.HasExited -and $wait.ElapsedMilliseconds -lt 40000) {
                    try { $mapping=[MemoryMappedFile]::OpenExisting($name,[MemoryMappedFileRights]::Read) }
                    catch [IO.FileNotFoundException] { Start-Sleep -Milliseconds 25; continue }
                    $view=$mapping.CreateViewAccessor(0,32832,[MemoryMappedFileAccess]::Read)
                    break
                }
                while ($view -and !$owner.HasExited -and $view.ReadInt64(32) -lt 1 -and $wait.ElapsedMilliseconds -lt 40000) {
                    Start-Sleep -Milliseconds 10
                }
                $valid=$view -and $view.ReadInt64(0) -eq 0x42455031 -and $view.ReadInt64(8) -eq $proc.Id -and
                    $view.ReadInt64(16) -eq 256 -and $view.ReadInt64(24) -eq 128 -and
                    $view.ReadInt64(64) -eq 1 -and $view.ReadInt64(72) -eq 0 -and
                    $view.ReadInt64(176) -eq 0 -and $view.ReadInt64(184) -eq 0 -and $view.ReadInt64(64) -eq 1
            }
            if (!$owner.WaitForExit(45000)) { throw 'Transport owner window timeout' }
            $stdout.Result,$stderr.Result | Set-Content "$dir/$mode-host.log"
            if ($owner.ExitCode -or $stdout.Result -notmatch "PASS $mode") { throw "Transport assertion: $dir/$mode-host.log" }
        } finally { Release-Child $owner }
        if (!$proc.WaitForExit(8000) -or $proc.ExitCode) { throw 'Player did not stop cleanly' }
        $original=$proc.Id
        if ($mode -eq 'performance') {
            if (!$valid -or $stdout.Result -notmatch 'finalPresents=(\d+)') { throw 'Invalid stream header or first frame' }
            Assert-Performance $view $Matches[1]
        } elseif ($view -and ($view.ReadInt64(0) -ne 42 -or $view.ReadInt64(32))) { throw 'Existing mapping overwritten' }
    } finally {
        if ($view) { $view.Dispose() }
        if ($mapping) { $mapping.Dispose() }
        Release-Child $proc
    }
    $save=[IO.File]::ReadAllBytes("$profiles/$app/p1/state.bin")
    $phase=[BitConverter]::ToUInt32($save,"BEPF1:$($app):p1:".Length+4)
    if (($mode -eq 'keys' -and $phase -ne 0) -or ($mode -in 'steps','blocked','restored' -and $phase -ne 13) -or
        ($mode -eq 'performance' -and $phase -ne 1) -or
        ($mode -eq 'play' -and ($phase -lt 2 -or $phase -gt 24))) { throw "Unexpected simulation phase $phase in $mode" }

    # Reopen with the ordinary GPU verifier. Its state digest and application ID
    # checks guard against reading an unrelated or incomplete save.
    $proc=New-Game -Check
    try {
        $log=$proc.StandardError.ReadToEndAsync()
        $hash=Read-Frame $mode 0 -Png
        $proc.StandardInput.Close()
        if (!$proc.WaitForExit(10000) -or $proc.ExitCode) { throw 'Reopen failed' }
        $playerLog=$log.Result
        $playerLog | Set-Content "$dir/$mode-player.log"
        Get-GameTrace ($metrics.Count-1)
        $row=$metrics[$metrics.Count-1]
        $row.originalPid=$original
        $row.phase=$phase
        $expected=$mode -eq 'play' ? (1+($phase-1)*$settings.speed) : $phase
        if ($sprites -and $row.state.tick -ne $expected) { throw "Wrong tick count: expected $expected actual $($row.state.tick)" }
        if (!$sprites -and $row.state.phase -ne $phase) { throw '3D presentation phase mismatch' }
        "$mode pid=$original phase=$phase speed=$($settings.speed) sha256=$hash"
    } finally { Release-Child $proc }
}
if ($metrics[0].sha256 -eq $metrics[1].sha256) { throw 'Manual steps produced no GPU change' }
if ($Controls) {
    if ($metrics[1].sha256 -ne $metrics[3].sha256) { throw 'Blocked input leaked into an equal-tick frame' }
    if ($metrics[1].sha256 -eq $metrics[4].sha256) { throw 'Fresh D press after keyboard restore had no effect' }
}
$metrics|ConvertTo-Json -Depth 6|Set-Content "$dir/transport.json"
"Native player transport passed: $dir"
