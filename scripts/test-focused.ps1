#requires -Version 7.7
# Caller supplies a private suite directory with a reviewed set of test files.
function Invoke-BeFocusedSuite {
    param([string]$Compiler,[System.Collections.IDictionary]$Cases,[int]$Jobs,
          [int]$TimeoutSeconds,[Diagnostics.Stopwatch]$Timer)
    $queue=[Collections.Generic.List[object]]::new()
    foreach ($name in $Cases.Keys) {
        $cmd=@('test',"tests/$name")
        if ($Cases[$name]) { $cmd+=$Cases[$name] }
        $cmd+=@('--strict','--quiet','-j',"$Jobs")
        $queue.Add(@{argv=$cmd})
        $queue.Add(@{argv=($cmd+'--native')})
    }
    $prepareMs=$Timer.ElapsedMilliseconds
    $done=0
    $vm=0
    $total=0
    $names=@($Cases.Keys)
    $tail=[Collections.Generic.Queue[string]]::new()
    try {
        Invoke-BeTestQueue $Compiler $queue $TimeoutSeconds $Cases | ForEach-Object {
            if ($_ -match '^result: ([1-9]\d*) passed, 0 skipped, 0 failed, (\d+) total$') {
                if ($vm -or $Matches[1] -ne $Matches[2]) { throw 'Invalid interpreter count' }
                $vm=[int]$Matches[1]
            } elseif ($_ -match '^native: ([1-9]\d*) passed, 0 failed, 0 unsupported, 1 file\(s\)$') {
                if (!$vm -or $vm -ne [int]$Matches[1]) { throw 'Backend count mismatch' }
                $total+=$vm
                $done++
                $vm=0
            } elseif ($_.Trim()) {
                if ($tail.Count -ge 10) { [void]$tail.Dequeue() }
                $tail.Enqueue($_)
            }
        }
        if ($vm -or $done -ne $Cases.Count) { throw 'Missing paired test results' }
    } catch {
        $phase=if ($vm) { 'native' } else { 'interpreter' }
        $target=$names[[Math]::Min($done,$names.Length-1)]
        throw "Test $target $phase failed. $_`n$($tail -join "`n")"
    }

    $targets=@(foreach ($name in $names) {
        $id=$name -creplace '\.test\.wang$',''
        if ($Cases[$name]) { $id+=':'+$Cases[$name] }
        $id
    })
    $elapsed=$Timer.ElapsedMilliseconds
    [ordered]@{ok=$true;targets=$targets;vm=$total;native=$total;ms=$elapsed;prepareMs=$prepareMs;runMs=($elapsed-$prepareMs)} | ConvertTo-Json -Compress
}

function Invoke-BeTestQueue($Compiler,$Queue,$TimeoutSeconds,$Cases) {
    if (!$Cases.Contains('engine_frame.test.wang') -and !$Cases.Contains('urp_pipeline.test.wang')) {
        $first=$Queue[0].argv
        $Queue.RemoveAt(0)
        Invoke-BeProcess $Compiler $first $TimeoutSeconds -TestQueue $Queue.ToArray()
        return
    }
    # Compare each backend before another test can replace its golden frame.
    foreach ($job in $Queue) {
        Invoke-BeProcess $Compiler $job.argv $TimeoutSeconds
        $name=$job.argv[1].Substring(6)
        Test-BeRenderedFrames $name $Cases[$name]
    }
}

function Test-BeRenderedFrames($Name,$Filter) {
    # Only a selected PNG producer requires a golden comparison.
    foreach ($shot in @(
        @('engine_frame.test.wang','engine_frame_writes_png','engine-frame'),
        @('urp_pipeline.test.wang','minimum_png','urp-minimum'),
        @('urp_pipeline.test.wang','full_png','urp-full')
    )) {
        if ($Name -ne $shot[0] -or !$shot[1].Contains([string]$Filter)) { continue }
        $png=$shot[2]+'.png'
        if ((Get-FileHash -LiteralPath "tests/fixtures/visual/$png").Hash -ne
            (Get-FileHash -LiteralPath "build/shots/$png").Hash) { throw "Renderer changed: $png" }
    }
}
