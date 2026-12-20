#requires -Version 7.7
param([switch]$Sprites,[string]$Engine="$PSScriptRoot/..",[string]$Wang=$env:WANG_EXE,
      [ValidateSet('wgl','d3d12')][string]$GraphicsBackend='wgl',[switch]$CheckBuild,[switch]$Aspects)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../tools/resolve-gui.ps1"
$guiRoot=Get-BeGuiRoot
. "$PSScriptRoot/tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$Engine=(Get-Item -LiteralPath $Engine).FullName
$old=$env:WANG_EXE
$prev=$env:LOCALAPPDATA
Push-Location $PSScriptRoot
try {
    $env:WANG_EXE=$Wang
    $out=[IO.Directory]::CreateDirectory("$PSScriptRoot/build/pair-$([guid]::NewGuid().ToString('N'))").FullName
    "Evidence: $out"
    $project="$out/星海 Pair"
    $id=$Sprites ? 'demo2d' : 'demo3d'
    & "$Engine/tools/templates.ps1" -Action Create -Id $id -ScenePreset gameplay -Project $project
    if ($LASTEXITCODE) {throw 'Create failed'}
    [IO.File]::WriteAllText("$project/.editor-disposable",'yes')
    $app=(Get-Content "$project/player.settings.json" -Raw|ConvertFrom-Json).applicationId
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/Duo.wang' -OutDir "$out/bin" -Root $PSScriptRoot -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    $env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$out/profiles").FullName
    $api=$GraphicsBackend.ToLowerInvariant()
    $mode=$CheckBuild ? 'build' : 'pair'
    Copy-Item -Recurse -LiteralPath "$guiRoot/fonts/private" -Destination "$out/bin/fonts"
    $options=@()
    if ($Aspects) { $options+='aspects' }
    & "$out/bin/BlackEngine-Editor.exe" $project $Engine $out $api $mode @options | Tee-Object -FilePath "$out/session.log"
    if ($LASTEXITCODE -or !(Select-String -LiteralPath "$out/session.log" -SimpleMatch 'Dual Game PASS')) {throw 'Native pair test failed'}
    $root="$env:LOCALAPPDATA/BlackEngine/EditorPlayers/$app"
    foreach ($p in 'p1','p2') {
        $profile=Get-Content "$root/$p/player.json" -Raw|ConvertFrom-Json
        if ($profile.playerId -cne $p -or $profile.applicationId -cne $app -or $profile.pid -ne 0 -or !(Test-Path "$root/$p/state.bin")) {throw "Invalid final $p profile"}
        $profile
    }
    if ((Get-FileHash "$root/p1/state.bin").Hash -eq (Get-FileHash "$root/p2/state.bin").Hash) {throw 'Expected different saves'}
    $captured=Get-Content -LiteralPath "$out/session.log"
    if ("Embedded API $api" -notin $captured -or ($CheckBuild -and !($captured -match "^Build $api PASS;"))) {throw 'Backend selection not exercised'}
    foreach ($id in 'p1','p2') {
        $wanted=$id -eq 'p1' ? 2 : 1
        $info=Get-Content "$root/$id/player.json" -Raw | ConvertFrom-Json
        if ($info.revision -ne $wanted) {throw "Unexpected save revision for $id"}
        $pids=@($captured | ForEach-Object {
            if ($_ -match "^Client (\d+) .*-$id\.bmp$") { $Matches[1] }
        } | Sort-Object -Unique)
        if ($pids.Count -ne $wanted) {throw "Cannot account for $id processes"}
        foreach ($playerPid in $pids) {
            $journal=Get-Content -LiteralPath "$root/$id/BlackEngine/Games/$app/logs/player.log"
            if ($api -eq 'd3d12') {
                if (!($journal -match "pid=$playerPid event=d3d12 value=0") -or
                    !($journal -match "pid=$playerPid event=d3d12-present value=[1-9]") -or
                    ($journal -match "pid=$playerPid event=wgl ")) {
                    throw "Missing D3D12 Present or unexpected WGL in $id pid=$playerPid"
                }
            } elseif (!($journal -match "pid=$playerPid event=wgl value=0 renderer=.+") -or ($journal -match "pid=$playerPid event=d3d12 ")) {
                throw "Missing WGL or unexpected D3D12 in $id pid=$playerPid"
            }
        }
    }

    # Compare independent client captures against the child rectangles in the
    # same process-owned parent. Render frames are not synchronized, so allow
    # movement between captures and test coverage, not exact frame identity.
    $evidence=[Collections.Generic.List[object]]::new()
    $phases='initial','moved','reopened','inspect','restored'
    # 0 free, 1 landscape, 2 portrait. The two rotate actions must affect
    # only their own seat, and Esc must preserve the previous mixed pair.
    $ratios=[ordered]@{
        landscape=1,0; mixed=1,2; kept=1,2; tall=2,2
        swapped=2,1; singlewide=0,1; free=0,0
        stacked=0,0; sidebyside=0,0
    }
    $scales=[ordered]@{
        scaled=75,100; scaledpair=75,50; stats=75,50
        isolated=75,50; resumed=75,100; fit=100,100
    }
    if ($Aspects) {
        $phases+=@($ratios.Keys)+@($scales.Keys)
        $pinned=$null
        foreach ($phase in $phases) {
            if (!$ratios.Contains($phase) -and !$scales.Contains($phase)) { continue }
            if ($phase -in 'stats','isolated') { continue }
            $lines=@($captured -match "^Aspect $phase PASS ")
            if ($lines.Count -ne 1 -or $lines[0] -notmatch "^Aspect $phase PASS (\d+ \d+)$") { throw "Missing aspect proof: $phase" }
            if (!$pinned) { $pinned=$Matches[1] }
            if ($pinned -ne $Matches[1]) { throw "Player replacement at $phase" }
        }
        if ("Session controls PASS $pinned" -notin $captured) { throw 'Controls did not preserve both players' }
        foreach ($proof in 'Layout split','Split focus','Layout classic') {
            if ("$proof PASS $pinned" -notin $captured) { throw "No same-process proof for $proof" }
        }
        $phases+='split','splitScene','classic'
        $samples=foreach ($seat in 'p1','p2') {
            $lines=@($captured -match "^Stats $seat ")
            if ($lines.Count -ne 1 -or $lines[0] -notmatch "^Stats $seat (\d+) (\d+) (\d+) (\d+) (\d+) (\d+)$") {
                throw "Missing $seat native statistics"
            }
            $sample=[ordered]@{player=$seat;pid=[int]$Matches[1];start=[long]$Matches[2];frames=[long]$Matches[3]
                nativeFrames=[long]$Matches[4];fps=[long]$Matches[5];nativeFps=[long]$Matches[6]}
            if ($sample.start -lt 1 -or $sample.frames -le $sample.start -or $sample.nativeFrames -lt $sample.frames -or
                $sample.fps -lt 1 -or $sample.nativeFps -lt 1) { throw "Invalid $seat frame counters" }
            $sample
        }
        if (($samples.pid -join ' ') -ne $pinned) { throw 'Stats collected from different processes' }
        $flags=@($captured -match '^Flags ')
        if ($flags.Count -ne 9 -or $flags[0] -ne 'Flags initial 1 1' -or $flags[-1] -ne 'Flags Audio1 1 1') {
            throw 'Incomplete keyboard/audio controls evidence'
        }
        [ordered]@{stats=$samples;flags=$flags}|ConvertTo-Json -Depth 4|Set-Content -LiteralPath "$out/controls.json"
    }
    foreach ($label in $phases) {
        $isSplit=$label -in 'split','splitScene'
        $chrome=[Drawing.Bitmap]::new("$out/$label-workspace.bmp")
        try {
            $chrome.Save("$out/$label-workspace.png",[Drawing.Imaging.ImageFormat]::Png)
            if ($isSplit) {
                # PrintWindow can omit the editor's OpenGL layer. Check the
                # Scene canvas in its own framebuffer above the actual P2 HWND.
                $p2=@($captured -match "^Viewport $label p2 ")
                if ($p2.Count -ne 1 -or $p2[0] -notmatch '^Viewport \w+ p2 (\d+) (\d+) (\d+) (\d+)$') {
                    throw "No P2 bounds for $label"
                }
                $right=[int]$Matches[1]+[int]$Matches[3]
                $bottom=[int]$Matches[2]-82
                if ($right -gt $chrome.Width-250 -or $bottom -lt 260 -or $bottom -gt $chrome.Height-240) {
                    throw "Bad Scene/Game split at $right,$bottom"
                }
                $sceneColors=[Collections.Generic.HashSet[int]]::new()
                $lit=0
                for ($y=156;$y -lt $bottom-38;$y+=3) {
                    for ($x=64;$x -lt $right-64;$x+=3) {
                        $pixel=$chrome.GetPixel($x,$y)
                        [void]$sceneColors.Add($pixel.ToArgb() -band 0xffffff)
                        if ($pixel.R+$pixel.G+$pixel.B -gt 350) { $lit++ }
                    }
                }
                if ($lit -lt 16 -or $sceneColors.Count -lt 16) { throw "Empty Scene over players at $label" }
                "$label Scene colors=$($sceneColors.Count) lit=$lit"
            }
        }
        finally {$chrome.Dispose()}
        $parent=[Drawing.Bitmap]::new("$out/$label-editor.bmp")
        $a=[Drawing.Bitmap]::new("$out/$label-p1.bmp")
        $b=[Drawing.Bitmap]::new("$out/$label-p2.bmp")
        try {
            $parent.Save("$out/$label-editor.png",[Drawing.Imaging.ImageFormat]::Png)
            foreach ($id in 'p1','p2') {
                $frame=$id -eq 'p1' ? $a : $b
                $entry=@($captured | Where-Object { $_.StartsWith("Viewport $label $id ") })
                if ($entry.Count -ne 1 -or $entry[0] -notmatch '^Viewport \w+ p[12] (\d+) (\d+) (\d+) (\d+)$') {throw "$label $id missing child geometry"}
                $x0=[int]$Matches[1]; $y0=[int]$Matches[2]
                $width=[int]$Matches[3]; $height=[int]$Matches[4]
                if ($frame.Width -ne $width -or $frame.Height -ne $height -or $x0+$width -gt $parent.Width -or $y0+$height -gt $parent.Height) {throw "$label $id wrong child viewport"}
                $colors=[Collections.Generic.HashSet[int]]::new()
                $visible=0; $same=0; $count=0; $bright=0; $changed=0; $different=0
                $initial=[Drawing.Bitmap]::new("$out/initial-$id.bmp")
                $ratio=0
                if ($ratios.Contains($label)) { $ratio=$ratios[$label][[int]($id -eq 'p2')] }
                $percent=100
                if ($scales.Contains($label)) { $percent=$scales[$label][[int]($id -eq 'p2')] }
                $compareInitial=!$isSplit -and $label -notin 'inspect','stacked' -and !$ratio -and $percent -eq 100
                $comparePlayers=$id -eq 'p1' -and $a.Width -eq $b.Width -and $a.Height -eq $b.Height
                try {
                    if ($isSplit) {
                        $left=if ($id -eq 'p1') { 8 } else { 16+$a.Width }
                        if ($x0 -ne $left -or $y0+$height -ne $parent.Height-38 -or
                            $width -ne $a.Width -or $height -ne $a.Height) { throw "Wrong $label $id position" }
                        if ($label -eq 'splitScene') {
                            $pane=$evidence | Where-Object { $_.phase -eq 'split' -and $_.player -eq $id }
                            if ($x0 -ne $pane.x -or $y0 -ne $pane.y -or $width -ne $pane.width -or $height -ne $pane.height) {
                                throw "Scene focus unexpectedly resized $id"
                            }
                        }
                    } elseif ($scales.Contains($label)) {
                        $pane=$evidence | Where-Object { $_.phase -eq 'sidebyside' -and $_.player -eq $id }
                        $usable=$pane.height
                        if ($label -eq 'stats') { $usable-=56 }
                        $w=[Math]::Floor(($pane.width*$percent+50)/100)
                        $h=[Math]::Floor(($usable*$percent+50)/100)
                        if ($width -ne $w -or $height -ne $h -or $x0 -ne $pane.x+[Math]::Floor(($pane.width-$w)/2) -or
                            $y0 -ne $pane.y+[Math]::Floor(($usable-$h)/2)) { throw "$label $id expected centered $percent% scale" }
                    } elseif ($label -eq 'stacked') {
                        # Both stacked seats span the free Game region, including
                        # any odd column previously lost to the half-width split.
                        $pane=$evidence | Where-Object { $_.phase -eq 'free' -and $_.player -eq 'p1' }
                        $full=$parent.Width-($pane.x-12)-320-24
                        $half=[Math]::Floor(($pane.height-8)/2)
                        $top=$pane.y
                        if ($id -eq 'p2') { $top+=$half+8 }
                        if ($x0 -ne $pane.x -or $y0 -ne $top -or $width -ne $full -or $height -ne $half) {
                            throw "Stacked $id expected $full x $half at ($($pane.x),$top)"
                        }
                    } elseif ($ratio) {
                        $pane=$evidence | Where-Object { $_.phase -eq 'restored' -and $_.player -eq $id }
                        $rw,$rh=if ($ratio -eq 1) { 16,9 } else { 9,16 }
                        $scale=[Math]::Min(($pane.width/$rw),($pane.height/$rh))
                        if ([Math]::Abs($width-$scale*$rw) -gt 0.5 -or [Math]::Abs($height-$scale*$rh) -gt 0.5 -or
                            [Math]::Abs(2*($x0-$pane.x)+$width-$pane.width) -gt 1 -or [Math]::Abs(2*($y0-$pane.y)+$height-$pane.height) -gt 1) {
                            throw "$label $id expected a centered $rw x $rh aspect within its free pane"
                        }
                    } elseif ($label -eq 'inspect') {
                        if ($width -ge $initial.Width -or $height -le $initial.Height) {throw "Inspect did not resize $id"}
                    } elseif ($width -ne $initial.Width -or $height -ne $initial.Height) {
                        throw "$label $id should match the initial client size"
                    }
                    for ($y=2;$y -lt $height;$y+=3) {
                        for ($x=2;$x -lt $width;$x+=3) {
                            $pixel=$frame.GetPixel($x,$y)
                            $rgb=$pixel.ToArgb() -band 0xffffff
                            [void]$colors.Add($rgb)
                            if ($pixel.R+$pixel.G+$pixel.B -gt 70) {$visible++}
                            if ($pixel.R+$pixel.G+$pixel.B -gt 380) {$bright++}
                            if (($parent.GetPixel($x0+$x,$y0+$y).ToArgb() -band 0xffffff) -eq $rgb) {$same++}
                            if ($compareInitial -and ($initial.GetPixel($x,$y).ToArgb() -band 0xffffff) -ne $rgb) {$changed++}
                            if ($comparePlayers -and ($b.GetPixel($x,$y).ToArgb() -band 0xffffff) -ne $rgb) {$different++}
                            $count++
                        }
                    }
                } finally {$initial.Dispose()}
                $result=[ordered]@{phase=$label;player=$id;x=$x0;y=$y0;width=$width;height=$height;samples=$count;visible=$visible;bright=$bright;colors=$colors.Count;parentMatch=$same;changed=$changed}
                if (!$compareInitial) {$result.changed=$null} # Different raster dimensions.
                if ($comparePlayers) {$result['vsP2']=$different}
                $result | ConvertTo-Json -Compress
                $evidence.Add($result)
                if ($colors.Count -lt 24 -or $bright -lt 30 -or $visible -lt $count/4 -or $same -lt $count/2) {
                    throw "$label $id missing game content or not visible in editor"
                }
                if ($label -eq 'moved' -and $id -eq 'p1' -and ($changed -lt 50 -or $different -lt 50)) {
                    throw 'P1 input did not produce a visually distinct player viewport'
                }
            }
        } finally {$a.Dispose();$b.Dispose();$parent.Dispose()}
    }
    $evidence | ConvertTo-Json | Set-Content -LiteralPath "$out/pixels.json"
    if ($Aspects) {
        # Actual editor pixels, not the player image or the counter log.
        # Each reserved stats strip must gain readable ink when opened.
        $before=[Drawing.Bitmap]::new("$out/scaledpair-workspace.bmp")
        $after=[Drawing.Bitmap]::new("$out/stats-workspace.bmp")
        try {
            foreach ($pane in ($evidence | Where-Object phase -eq 'sidebyside')) {
                $ink=0
                for ($y=$pane.y+$pane.height-56;$y -lt $pane.y+$pane.height;$y+=2) {
                    for ($x=$pane.x;$x -lt $pane.x+$pane.width;$x+=2) {
                        $pixel=$after.GetPixel($x,$y)
                        if ($pixel.G -ge 145 -and $pixel.ToArgb() -ne $before.GetPixel($x,$y).ToArgb()) { $ink++ }
                    }
                }
                if ($ink -lt 20) { throw "Missing stats panel text for $($pane.player)" }
                "Stats $($pane.player) changed ink samples: $ink"
            }
        } finally { $before.Dispose();$after.Dispose() }
    }
    # The Inspect row overlaps the *previous* P2 child. Require actual label
    # pixels inside that overlap as well as the native visibility/hit checks.
    function CheckMenu([string]$name,[string]$phase,[string[]]$seats) {
        $entry=@($captured | Where-Object { $_.StartsWith("$name row ") })
        if ($entry.Count -ne 1 -or $entry[0] -notmatch "^$name row (\d+) (\d+) (\d+) (\d+)$") {throw "Missing $name row"}
        $x0=[int]$Matches[1]; $y0=[int]$Matches[2]
        $x1=$x0+[int]$Matches[3]; $y1=$y0+[int]$Matches[4]
        $base="$out/$($name.ToLowerInvariant())-menu"
        $menu=[Drawing.Bitmap]::new("$base.bmp")
        try {
            $menu.Save("$base.png",[Drawing.Imaging.ImageFormat]::Png)
            $ink=0
            foreach ($pane in ($evidence | Where-Object { $_.phase -eq $phase -and $_.player -in $seats })) {
                $right=[Math]::Min($x1,($pane.x+$pane.width))
                $bottom=[Math]::Min($y1,($pane.y+$pane.height))
                for ($y=[Math]::Max($y0,$pane.y);$y -lt $bottom;$y++) {
                    for ($x=[Math]::Max($x0,$pane.x);$x -lt $right;$x++) {
                        if ($menu.GetPixel($x,$y).G -ge 145) { $ink++ }
                    }
                }
            }
            if ($ink -lt 20) { throw "Missing $name menu text over previous $seats rectangle" }
            "$name menu overlap pixels: $ink"
        } finally { $menu.Dispose() }
    }
    CheckMenu 'Layout' 'reopened' 'p2'
    if ($Aspects) { CheckMenu 'Aspect' 'restored' @('p1','p2') }

    if ((Get-Process Game -ErrorAction Ignore|Where-Object Path -eq "$project\build\player\Game.exe")) {throw 'Orphan player'}
} finally {
    $env:WANG_EXE=$old
    $env:LOCALAPPDATA=$prev
    Pop-Location
}
