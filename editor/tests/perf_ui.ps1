#requires -Version 7.7
param([string]$Wang=$env:WANG_EXE,[string]$Engine="$PSScriptRoot/../..",[switch]$Post,[switch]$PostCancel,[switch]$AllowForeground)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../tools/resolve-gui.ps1"
$guiRoot=Get-BeGuiRoot
& "$PSScriptRoot/require-foreground.ps1" -AllowForeground:$AllowForeground
if ($PostCancel) { $Post=$true }
Set-StrictMode -Version Latest
$root=[IO.Path]::GetFullPath("$PSScriptRoot/..")
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$Engine=(Get-Item -LiteralPath $Engine).FullName
$out=[IO.Directory]::CreateDirectory("$root/build/perf-ui-$([guid]::NewGuid().ToString('N'))").FullName
"Performance evidence: $out"

function ProjectSnapshot([string]$project) {
    $paths=Get-ChildItem -LiteralPath $project -Force | Where-Object {
        $_.Name -notin 'build','target','dist','.wang-tmp'
    } | ForEach-Object {
        if ($_.LinkType) { throw 'Unexpected project link' }
        $_
        if ($_.PSIsContainer) { Get-ChildItem -LiteralPath $_.FullName -Recurse -Force }
    }
    ($paths | Sort-Object FullName | ForEach-Object {
        if ($_.LinkType) { throw 'Unexpected project link' }
        if ($_.PSIsContainer) { $_.FullName }
        elseif ($Post -and $_.FullName -ceq [IO.Path]::GetFullPath("$project/assets/post.json")) {
            # Only this asset may change. Check the final bytes against the saved revision.
        }
        else { $_.FullName+':'+(Get-FileHash -LiteralPath $_.FullName).Hash }
    }) -join [Environment]::NewLine
}
function CheckSettings([string]$project,[string]$dir,[string[]]$lines) {
    $asset="$project/assets/post.json"
    $hash=(Get-FileHash -LiteralPath $asset).Hash
    if ("Saved post $hash" -notin $lines) { throw 'Saved post revision changed during Play' }
    $settings=& "$Engine/tools/read-post-settings.ps1" -Project $project
    if (!$settings.enabled -or $settings.tonemap -or $settings.saturation -ne 0 -or $settings.brightness -ne 0 -or
        $settings.contrast -ne 256 -or $settings.vignette_strength -ne 0 -or $settings.bloom_strength -ne 0) {
        throw 'Editor did not save the Mono preset'
    }
    foreach ($preset in 'slider','cinema','mono','conflict') {
        $bmp=[Drawing.Bitmap]::new("$dir/$preset-settings.bmp")
        try {
            if ($bmp.Width -lt 1920 -or $bmp.Height -lt 1080) { throw "Undersized $preset settings capture" }
            $bmp.Save("$dir/$preset-settings.png",[Drawing.Imaging.ImageFormat]::Png)
        } finally { $bmp.Dispose() }
    }
}
function Bounds([string[]]$lines,[string]$key,[int]$fields) {
    $entry=@($lines | Where-Object { $_.StartsWith("$key ") })
    if ($entry.Count -ne 1) { throw "Expected one $key line" }
    $tokens=$entry[0].Substring($key.Length+1).Split(' ')
    # BEP1 allows up to 60 seconds in nanoseconds.
    if ($key -eq 'GPU') { $values=[long[]]$tokens } else { $values=[int[]]$tokens }
    if ($values.Count -ne $fields) { throw "Malformed $key" }
    $values
}
function MeasurePacing([string]$dir,[string[]]$lines,[string]$api,[int]$playerPid) {
    $data=Bounds $lines 'Pacing' 125
    $owner,$first,$last,$presented,$warmMs=$data[0..4]
    $us=$data[5..124]
    $sorted=$us | Sort-Object
    if ($owner -ne $playerPid -or $warmMs -lt 500 -or $first -le 1 -or $last-$first -ne 119 -or
        $last -gt $presented -or $sorted[0] -le 0) {
        throw "$api invalid 120-frame pacing window: PID $owner, warm-up $warmMs ms, frames $first..$last, Presents $presented"
    }
    # Throughput over the full interval sum (not the mean of instantaneous
    # FPS), median of the two middle durations and nearest-rank p95.
    $fps=120000000.0/($us | Measure-Object -Sum).Sum
    $p50=($sorted[59]+$sorted[60])/2000.0
    $p95=$sorted[113]/1000.0
    # This is a local hardware regression gate, not a cross-machine SLA.
    $passed=$fps -ge 50 -and $fps -le 70 -and $p50 -ge 13 -and $p50 -le 21
    $report=[ordered]@{backend=$api;pid=$owner;warmupMs=$warmMs;first=$first;last=$last;presented=$presented
        count=$us.Count;averageFps=$fps;p50Ms=$p50;p95Ms=$p95;passed=$passed;intervalsUs=$us}
    $report | ConvertTo-Json | Set-Content -LiteralPath "$dir/pacing.json"
    $report
}
function CheckFrame([string]$dir,[string[]]$lines,[string]$phase) {
    $x,$y,$w,$h,$rowX,$rowY,$rowW,$rowH,$selected,$count=Bounds $lines "Panel $phase" 10
    $workspace=[Drawing.Bitmap]::new("$dir/$phase-workspace.bmp")
    try {
        $width=$workspace.Width; $height=$workspace.Height
        if ($width -lt 1920 -or $height -lt 1080) { throw "Undersized Editor: ${width}x$height" }
        $workspace.Save("$dir/$phase-workspace.png",[Drawing.Imaging.ImageFormat]::Png)
        # The chart cursor must follow the selected frame, not stay at the
        # right edge. Verify the main submission is visibly selected too.
        $expected=$x+[Math]::Min($w-2,[int][Math]::Floor(($selected+0.5)*$w/$count))
        $cursor=0; $trace=0; $gpuTrace=0; $highlight=0
        for ($j=$y;$j -lt $y+$h;$j++) {
            for ($i=$x;$i -lt $x+$w;$i++) {
                $rgb=$workspace.GetPixel($i,$j).ToArgb() -band 0xffffff
                if ($rgb -eq 0xe5f2ff -and [Math]::Abs($i-$expected) -le 1) { $cursor++ }
                if ($rgb -eq 0x83daff) { $trace++ }
                if ($rgb -eq 0xf6ae62) { $gpuTrace++ }
            }
        }
        for ($j=$rowY;$j -lt $rowY+$rowH;$j+=2) {
            for ($i=$rowX;$i -lt $rowX+$rowW;$i+=2) {
                if (($workspace.GetPixel($i,$j).ToArgb() -band 0xffffff) -eq 0x315d86) { $highlight++ }
            }
        }
        if ($cursor -lt $h -or $trace -lt 5 -or $gpuTrace -lt 5 -or $highlight -lt 30) {
            throw "$phase incomplete chart/selection: cursor=$cursor trace=$trace gpu=$gpuTrace selectedRow=$highlight"
        }
        $result=[ordered]@{phase=$phase;width=$width;height=$height;selected=$selected;count=$count
            cursorPixels=$cursor;intervalPixels=$trace;gpuPixels=$gpuTrace;selectedRowPixels=$highlight}
        if ($phase -notin 'clear','particles','post','present') { $result['mainPixels']=$highlight }
    } finally { $workspace.Dispose() }
    if ($phase -eq 'stopped') { return $result }

    $playerPid,$left,$top,$pw,$ph=Bounds $lines "Viewport $phase" 5
    $parent=[Drawing.Bitmap]::new("$dir/$phase-editor.bmp")
    $player=[Drawing.Bitmap]::new("$dir/$phase-player.bmp")
    try {
        if ($parent.Width -ne $width -or $parent.Height -ne $height -or $player.Width -ne $pw -or
            $player.Height -ne $ph -or $left -ne 8 -or $top+$ph -ne $height-38 -or $left+$pw -ge $x) {
            throw "Wrong native client geometry: $phase"
        }
        $parent.Save("$dir/$phase-editor.png",[Drawing.Imaging.ImageFormat]::Png)
        $player.Save("$dir/$phase-player.png",[Drawing.Imaging.ImageFormat]::Png)
        $colors=[Collections.Generic.HashSet[int]]::new()
        $same=0; $samples=0
        $mono=$Post -and $phase -in 'live','post','present','resumed'
        for ($j=1;$j -lt $ph;$j+=4) {
            for ($i=1;$i -lt $pw;$i+=4) {
                $rgb=$player.GetPixel($i,$j).ToArgb() -band 0xffffff
                if ($mono -and $rgb -ne 0x010101*($rgb -band 255)) { throw "$phase still has color at $i,$j" }
                [void]$colors.Add($rgb)
                if (($parent.GetPixel($left+$i,$top+$j).ToArgb() -band 0xffffff) -eq $rgb) { $same++ }
                $samples++
            }
        }
        # Two independent PrintWindow calls can straddle a live Present.
        if ($phase -eq 'clear') {
            if ($colors.Count -ne 1 -or !$colors.Contains(0x152138) -or $same -ne $samples) {
                throw "Missing native clear: colors=$($colors.Count) matches=$same/$samples"
            }
        } elseif ($colors.Count -lt 8 -or (!$mono -and $colors.Count -lt 24) -or $same -lt $samples/2) {
            throw "$phase missing embedded player pixels ($same/$samples)"
        }
        $result['pid']=$playerPid; $result['colors']=$colors.Count
        $result['parentMatch']=$same; $result['samples']=$samples
        $result
    } finally { $player.Dispose(); $parent.Dispose() }
}

function CheckReplay([string]$dir,[string[]]$lines,[string]$api,[int]$playerPid) {
    $owner,$frame,$delivered,$gpuNs,$held,$tick,$instances=Bounds $lines 'GPU' 7
    $continued,$next,$newTick,$before,$after,$frozenTick=Bounds $lines 'Resumed' 6
    if ($owner -ne $playerPid -or $frame -le 0 -or $delivered -le $frame -or $delivered -gt $held -or
        $gpuNs -le 0 -or $gpuNs -gt 60000000000L -or $tick -le 0 -or ($api -eq 'd3d12') -ne ($instances -gt 0) -or
        $continued -ne $owner -or $next -le $held -or $frozenTick -lt $tick -or $newTick -le $frozenTick -or $after -le $before) {
        throw "$api invalid GPU sample or Play did not continue in PID $playerPid"
    }
    $steps=[ordered]@{clear=1;main=2}
    if ($instances) { $steps['particles']=3 }
    if ($Post) { $steps['post']=6 }
    $steps['present']=4
    $steps['main-again']=2
    $steps['resumed']=0
    $pixels=@{}
    $evidence=foreach ($phase in $steps.Keys) {
        if ($steps[$phase]) {
            $source,$sim,$stage=Bounds $lines "Preview $phase" 3
            if ($source -ne $frame -or $sim -ne $tick -or $stage -ne $steps[$phase]) {
                throw "$api $phase changed replay frame or applied the wrong draw"
            }
        }
        $proof=CheckFrame $dir $lines $phase
        if ($proof.pid -ne $owner -or ($steps[$phase] -and $proof.parentMatch -ne $proof.samples)) {
            throw "$api $phase embedded view differs from frozen player"
        }
        $client=Bounds $lines "Viewport $phase" 5
        if ($phase -eq 'clear') { $viewport=$client; $w=$client[3]; $h=$client[4] }
        if (($client -join ',') -ne ($viewport -join ',')) { throw "$api changed viewport at $phase" }
        # The native capture writes a 54-byte BMP header followed by bottom-up
        # BGRA32. Compare every RGB pixel, ignoring the undefined GDI alpha.
        $bytes=[IO.File]::ReadAllBytes("$dir/$phase-player.bmp")
        if ($bytes.Length -ne 54+4*$w*$h) { throw "Invalid native capture size: $phase" }
        $pixels[$phase]=[int[]]::new($w*$h)
        [Buffer]::BlockCopy($bytes,54,$pixels[$phase],0,$bytes.Length-54)
        $proof
    }
    $drawn=$changed=$moving=$colored=0
    $tint=77,184,255
    $composed=if ($instances) { 'particles' } else { 'main' }
    for ($i=0;$i -lt $w*$h;$i++) {
        $main=$pixels.main[$i] -band 0xffffff
        $final=$pixels.present[$i] -band 0xffffff
        if (($pixels['clear'][$i] -band 0xffffff) -ne 0x152138) { throw "$api wrong clear RGB at $i" }
        if ($main -ne 0x152138) { $drawn++ }
        if (($pixels['main-again'][$i] -band 0xffffff) -ne $main) { throw "$api nondeterministic main at $i" }
        if (($pixels.resumed[$i] -band 0xffffff) -ne $final) { $moving++ }
        $raw=$pixels[$composed][$i] -band 0xffffff
        if ($Post) {
            # The mono preset has no other effects. Compare every pixel to
            # the same frozen input (including the optional particle batch).
            $graded=$pixels.post[$i] -band 0xffffff
            if ($graded -ne $final) { throw "$api Present differs from Post at $i" }
            $blue=$raw -band 255
            if ($raw -ne 0x152138 -and $raw -ne 0x010101*$blue) { $colored++ }
            $luma=(54*($raw -shr 16)+183*(($raw -shr 8) -band 255)+19*$blue)/256.0
            $gray=$graded -band 255
            if ($graded -ne 0x010101*$gray -or [Math]::Abs($gray-$luma) -gt 1) {
                throw "$api Post is not the grayscale version of $composed at $i"
            }
        } elseif ($raw -ne $final) {
            throw "$api Present differs from $composed at $i"
        }
        if ($raw -eq $main) { continue }
        # The short-lived Canvas fixture is centered and source-over blended.
        # Scene motion elsewhere must not pass as a visible particle batch.
        if ([Math]::Abs(($i % $w)-$w/2) -gt 140) { throw "Unexpected change outside emitter at $i" }
        for ($c=0;$c -lt 3;$c++) {
            $a=($main -shr (8*$c)) -band 255
            $b=($raw -shr (8*$c)) -band 255
            if ($b -lt [Math]::Min($a,$tint[$c])-2 -or $b -gt [Math]::Max($a,$tint[$c])+2) {
                throw "Non-particle RGB change at $i"
            }
        }
        $changed++
    }
    if ($drawn -lt 1000 -or ($instances -and $changed -lt 24) -or $moving -eq 0) {
        throw "$api incomplete replay: main=$drawn particles=$changed resumed=$moving"
    }
    if ($Post -and $colored -lt 1000) { throw "$api not enough colored input pixels: $colored" }
    [ordered]@{backend=$api;pid=$owner;frame=$frame;tick=$tick;gpuNs=$gpuNs;deliveredAt=$delivered
        frozenLatest=$held;frozenTick=$frozenTick;mainPixels=$drawn;instances=$instances;particlePixels=$changed
        post=[bool]$Post;coloredInputPixels=$colored
        resumedAt=$next;resumedTick=$newTick;resumedChanged=$moving;captures=$evidence} |
        ConvertTo-Json -Depth 5 | Set-Content -LiteralPath "$dir/replay.json"
    "$api / PID $owner / frame #$frame / GPU $gpuNs ns (delivered #$delivered) / main $drawn px / particles $changed px / continued #$next"
}

function CheckReplayEdges([string]$dir,[string[]]$lines,[string]$api,[int]$playerPid) {
    $owner,$frame,$held,$tick,$still,$afterEsc,$continued,$afterResume=Bounds $lines 'PausedReplay' 8
    if ($owner -ne $playerPid -or $frame -le 0 -or $held -lt $frame -or $tick -le 0 -or
        $still -lt $held+16 -or $afterEsc -ne $tick -or $continued -le $still -or $afterResume -le $tick -or
        'Event key 27' -notin $lines) {
        throw "$api failed to preserve Play Pause through Esc"
    }
    $pid2,$old,$start,$end,$replacement,$skipped,$next,$newTick=Bounds $lines 'ExpiredReplay' 8
    if ($pid2 -ne $playerPid -or $old -lt $continued -or $start -lt $old -or $end-$start -lt 260 -or
        $replacement -lt $old+256 -or ($replacement-$old)%256 -ne 0 -or $skipped -le 0 -or
        $next -le $end -or $newTick -le $afterResume -or !($lines -match '^Rejected (Frame expired|帧已过期)')) {
        throw "$api did not reject and recover from an overwritten frame"
    }
    $paused=CheckFrame $dir $lines 'paused-exit'
    $recovered=CheckFrame $dir $lines 'expired'
    if ($paused.pid -ne $playerPid -or $recovered.pid -ne $playerPid) { throw "$api switched player" }
    [ordered]@{backend=$api;pid=$playerPid
        pausedEsc=@{frame=$frame;held=$held;tick=$tick;afterEscFrame=$still;afterEscTick=$afterEsc
            resumedAt=$continued;resumedTick=$afterResume;capture=$paused}
        expired=@{frame=$old;holdStart=$start;holdEnd=$end;replacement=$replacement;skipped=$skipped
            resumedAt=$next;resumedTick=$newTick;capture=$recovered}} |
        ConvertTo-Json -Depth 5 | Set-Content -LiteralPath "$dir/replay-edges.json"
    "$api / Esc kept tick $tick / rejected #$old after $($end-$start) frames / continued #$next"
}

$oldWang=$env:WANG_EXE
$oldLocal=$env:LOCALAPPDATA
Push-Location $root
try {
    $env:WANG_EXE=$Wang
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/PerfUi.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    Copy-Item -Recurse -LiteralPath "$guiRoot/fonts/private" -Destination "$out/bin/fonts"
    $pacingFailures=@()
    foreach ($demo in 'demo2d','demo3d') {
        $api=if ($demo -eq 'demo2d') { 'wgl' } else { 'd3d12' }
        $dir=[IO.Directory]::CreateDirectory("$out/$demo").FullName
        $env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$dir/profiles").FullName
        $project="$dir/性能 QA"
        & pwsh -NoProfile -File "$Engine/tools/templates.ps1" -Action Create -Id $demo -ScenePreset gameplay -Project $project
        if ($LASTEXITCODE) { throw "$demo Create failed" }
        [IO.File]::WriteAllText("$project/.editor-disposable",'yes')
        # Keep 2D on the single-batch path; 3D always has a visible Canvas
        # burst after tick one. Set up only this fresh disposable template.
        $fx="$project/assets/particles.json"
        if (Test-Path -LiteralPath $fx) { throw 'Expected a new template without particle settings' }
        if ($demo -eq 'demo3d') {
            $emitter=[ordered]@{format='blackengine.particles/1';enabled=$true;canvas=$true;seed=233
                count=48;life=16;interval=8;x=0;y=-350;z=0;rgb='FFB84D'}
            [IO.File]::WriteAllText($fx,($emitter | ConvertTo-Json -Compress))
        }
        $extra=@()
        $mode='solo'; $runs=2
        if ($Post) {
            if (Test-Path -LiteralPath "$project/assets/post.json") { throw 'Expected a new template without post settings' }
            $extra=if ($PostCancel) { ,@('cancel') } else { ,@('post') }; $mode='post'; $runs=1
        }
        $before=ProjectSnapshot $project
        $app=(Get-Content -LiteralPath "$project/player.settings.json" -Raw | ConvertFrom-Json).applicationId
        & "$out/bin/BlackEngine-Editor.exe" $project $Engine $dir $api @extra | Tee-Object -FilePath "$dir/session.log"
        if ($LASTEXITCODE) { throw "$api native session failed" }
        $lines=Get-Content -LiteralPath "$dir/session.log"
        if ("Performance $mode PASS $api" -notin $lines) { throw "$api session did not complete" }
        if ($before -cne (ProjectSnapshot $project)) { throw "$demo project changed" }
        if ($Post) { CheckSettings $project $dir $lines }
        $profiles="$env:LOCALAPPDATA/BlackEngine/EditorPlayers/$app"
        $profile=Get-Content -LiteralPath "$profiles/p1/player.json" -Raw | ConvertFrom-Json
        if ((Test-Path -LiteralPath "$profiles/p2") -or $profile.pid -ne 0 -or $profile.revision -ne $runs -or
            $profile.playerId -cne 'p1' -or $profile.applicationId -cne $app) { throw "$api profile isolation failed" }
        $phases=@('live')
        if (!$Post) { $phases+='selected','stopped','restart' }
        $proof=@(foreach ($phase in $phases) { CheckFrame $dir $lines $phase })
        $proof | ConvertTo-Json | Set-Content -LiteralPath "$dir/pixels.json"
        $owners=@($proof[0].pid)
        if (!$Post) {
            if ($proof[0].pid -ne $proof[1].pid -or $proof[0].pid -eq $proof[3].pid) { throw 'Invalid Play lifecycle' }
            $owners+=$proof[3].pid
        }
        $journal=Get-Content -LiteralPath "$profiles/p1/BlackEngine/Games/$app/logs/player.log"
        foreach ($playerPid in $owners) {
            if ($api -eq 'd3d12') {
                if (!($journal -match "pid=$playerPid event=d3d12 value=0") -or
                    !($journal -match "pid=$playerPid event=d3d12-present value=[1-9]") -or
                    ($journal -match "pid=$playerPid event=wgl ")) { throw "D3D12 mismatch for $playerPid" }
            } elseif (!($journal -match "pid=$playerPid event=wgl value=0 renderer=.+") -or
                ($journal -match "pid=$playerPid event=d3d12 ")) { throw "WGL mismatch for $playerPid" }
        }
        CheckReplay $dir $lines $api $owners[-1]
        if ($Post) {
            if ($PostCancel) { "$demo / $api Post slider cancellation only, not foreground drag" }
            "$demo / $api Mono post PASS: $dir"
            continue
        }
        CheckReplayEdges $dir $lines $api $proof[3].pid
        $pace=MeasurePacing $dir $lines $api $proof[0].pid
        $summary='{0} / {1}: 120 intervals, avg {2:F3} fps, p50 {3:F4} ms, p95 {4:F3} ms' -f $demo,$api,$pace.averageFps,$pace.p50Ms,$pace.p95Ms
        $summary
        if (!$pace.passed) {
            $pacingFailures+=$summary
        } else {
            "$demo / $api PASS: $dir"
        }
    }
    if ($pacingFailures.Count) {
        throw "Local solo Play pacing regression (expected avg 50..70 fps and p50 13..21 ms): $($pacingFailures -join '; '). Evidence: $out"
    }
} finally {
    $env:WANG_EXE=$oldWang
    $env:LOCALAPPDATA=$oldLocal
    Pop-Location
}
