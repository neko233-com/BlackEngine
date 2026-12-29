#requires -Version 7.5
# Both seats are real, non-probe games. Drive only HWNDs owned by these
# short-lived processes; never activate a window or send desktop input.
param([ValidateSet('wgl','d3d12')][string]$GraphicsBackend='wgl',[switch]$Sprites,[switch]$CustomDuo,[switch]$Particles,
      [ValidateRange(0,600)][int]$StateSoakSeconds=0)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
if (!$IsWindows -or [IntPtr]::Size -ne 8) { throw 'Requires Windows x64' }
if ($CustomDuo -and ($Sprites -or $StateSoakSeconds)) { throw 'CustomDuo tests demo3d frame sync only' }
if ($Sprites -and $StateSoakSeconds) { throw 'Passive state observer requires demo3d' }
$root=(Get-Item "$PSScriptRoot/../..").FullName
$run=[IO.Directory]::CreateDirectory("$root/build/sync-players/$([guid]::NewGuid().ToString('N'))").FullName
"Game sync evidence=$run"
$template=$Sprites ? 'demo2d' : 'demo3d'
$axis=$Sprites ? 'y' : 'z'
$project="$run/$template"
& "$root/tools/templates.ps1" -Action Create -Id $template -ScenePreset gameplay -Project $project *> "$run/build.log"
if ($Particles) {
    [ordered]@{
        format='blackengine.particles/1';enabled=$true;canvas=[bool]$Sprites
        seed=233;count=48;life=48;interval=24;x=0;y=1000;z=0;rgb='FFB84D'
    } | ConvertTo-Json -Compress | Set-Content -LiteralPath "$project/assets/particles.json" -Encoding utf8NoBOM

    # Independent interpreter reference: no sockets, host clock or GPU. Check
    # both players against it as well as comparing their whole common prefix.
    . "$root/tools/wang.ps1"
    $refDir=[IO.Directory]::CreateDirectory("$run/reference").FullName
    Copy-Item -LiteralPath "$root/src/particles/vfx.wang","$root/src/particles/player_emitter.wang" -Destination $refDir
    $canvas=$Sprites ? 'true' : 'false'
    @"
import "player_emitter.wang" as emitter;
@Version("1")
fn main() {
    const e = emitter.create(233, $canvas, 24, 48, 48, 0, 1000, 0, $([Convert]::ToInt32('FFB84D',16)));
    Io.Println(emitter.hash(e));
    var i: int64 = 0;
    while (i < 512) {
        i = emitter.advance(e, 1);
        if (i < 0) { return; }
        Io.Println(emitter.hash(e));
    }
}
"@ | Set-Content -LiteralPath "$refDir/reference.wang" -Encoding utf8NoBOM
    $vfxHashes=@(& (Get-Wang) run "$refDir/reference.wang")
    if ($LASTEXITCODE -or $vfxHashes.Count -ne 513 -or ($vfxHashes -cnotmatch '^\d+$')) { throw 'Invalid Wang particle reference' }
    $vfxHashes | Set-Content -LiteralPath "$refDir/hashes.txt" -Encoding ascii
}
if ($CustomDuo) {
    Copy-Item -LiteralPath "$root/examples/duo/duo.wang" -Destination "$project/src/duo.wang"
    # Space also triggers a local sound cue. Silence only the disposable
    # project's synthesized tones, never the machine or another app.
    $cues="$project/assets/player.audio.json"
    $bank=Get-Content -LiteralPath $cues -Raw | ConvertFrom-Json
    foreach ($clip in $bank.clips) { foreach ($tone in $clip.tones) { $tone[2]=0 } }
    $bank | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $cues
}
& "$root/tools/templates.ps1" -Action Build -GraphicsBackend $GraphicsBackend -Project $project *>> "$run/build.log"
if ($LASTEXITCODE) { throw "Build failed: $run/build.log" }
$app=& "$PSScriptRoot/check-profiles.ps1" -Project $project -GraphicsBackend $GraphicsBackend
$exe="$project/build/player/Game.exe"
$sha=(Get-FileHash -LiteralPath $exe).Hash

# Match test-present.ps1's hidden startup and off-screen, no-activate presentation.
$assembly=[Reflection.Emit.AssemblyBuilder]::DefineDynamicAssembly(
    [Reflection.AssemblyName]::new('Sync'+[guid]::NewGuid().ToString('N')),'RunAndCollect')
$type=$assembly.DefineDynamicModule('test').DefineType('SyncHwnd','Public,Sealed,Abstract')
function Add-WinApi([string]$Name,[type]$Result,[type[]]$Arguments) {
    $method=$type.DefinePInvokeMethod($Name,'user32.dll','Public,Static,PinvokeImpl','Standard',
        $Result,$Arguments,'Winapi','Unicode')
    $method.SetImplementationFlags($method.GetMethodImplementationFlags() -bor [Reflection.MethodImplAttributes]::PreserveSig)
}
Add-WinApi FindWindowExW ([IntPtr]) @([IntPtr],[IntPtr],[string],[IntPtr])
Add-WinApi GetWindowThreadProcessId ([int]) @([IntPtr],[int].MakeByRefType())
Add-WinApi GetWindowLongPtrW ([IntPtr]) @([IntPtr],[int])
Add-WinApi SetWindowLongPtrW ([IntPtr]) @([IntPtr],[int],[IntPtr])
Add-WinApi GetSystemMetrics ([int]) @([int])
Add-WinApi IsWindowVisible ([int]) @([IntPtr])
Add-WinApi ShowWindowAsync ([int]) @([IntPtr],[int])
Add-WinApi SetWindowPos ([int]) @([IntPtr],[IntPtr],[int],[int],[int],[int],[int])
Add-WinApi PostMessageW ([int]) @([IntPtr],[int],[IntPtr],[IntPtr])
$api=$type.CreateType()
$zero=[IntPtr]::Zero
function Owned($Seat,[IntPtr]$Window) {
    $owner=0
    return !$Seat.Process.HasExited -and $api::GetWindowThreadProcessId($Window,[ref]$owner) -and $owner -eq $Seat.Process.Id
}
function Post($Seat,[int]$Message,[int]$Key=0) {
    if (!(Owned $Seat $Seat.Hwnd) -or !$api::PostMessageW($Seat.Hwnd,$Message,[IntPtr]$Key,$zero)) {
        throw "Player unavailable: $($Seat.Id)"
    }
}
function Set-SeatVisibility($Seat,[bool]$Visible) {
    # SW_SHOWNOACTIVATE / SW_HIDE. Never transfer desktop focus to the game.
    if (!(Owned $Seat $Seat.Hwnd)) { throw 'Player HWND changed ownership' }
    [void]$api::ShowWindowAsync($Seat.Hwnd,($Visible ? 4 : 0))
    $wait=[Diagnostics.Stopwatch]::StartNew()
    do {
        if (!(Owned $Seat $Seat.Hwnd)) { throw 'Missing player during visibility change' }
        if ([bool]$api::IsWindowVisible($Seat.Hwnd) -eq $Visible) { return }
        Start-Sleep -Milliseconds 30
    } while ($wait.ElapsedMilliseconds -lt 5000)
    throw "Player did not reach visible=$Visible"
}
function Show-Offscreen($Seat) {
    $deadline=[Diagnostics.Stopwatch]::StartNew()
    while ($deadline.ElapsedMilliseconds -lt 10000) {
        if ($Seat.Process.HasExited) { throw "$($Seat.Id) exited on launch: $($Seat.Process.ExitCode)" }
        $hwnd=$zero
        do {
            $hwnd=$api::FindWindowExW($zero,$hwnd,'BlackEnginePlayer',$zero)
            if ($hwnd -ne $zero -and (Owned $Seat $hwnd)) {
                $ex=[long]$api::GetWindowLongPtrW($hwnd,-20)
                [void]$api::SetWindowLongPtrW($hwnd,-20,[IntPtr]($ex -bor 0x08000080))
                $x=$api::GetSystemMetrics(76)-2048
                $y=$api::GetSystemMetrics(77)-2048
                if (!(Owned $Seat $hwnd) -or !$api::SetWindowPos($hwnd,$zero,$x,$y,640,400,0x4054)) {
                    throw 'Cannot show test window offscreen'
                }
                Start-Sleep -Milliseconds 80
                if ($api::IsWindowVisible($hwnd)) { $Seat.Hwnd=$hwnd; return }
                break
            }
        } while ($hwnd -ne $zero)
        Start-Sleep -Milliseconds 25
    }
    throw "Missing player window: $($Seat.Id)"
}

function Start-Seat([string]$Id) {
    $path=[IO.Directory]::CreateDirectory("$profiles/$app/$Id").FullName
    # Existing files are deliberately unreadable, not merely hashed after play.
    # Other runs have no save at all and must not acquire one.
    if ($end -ne 'server') {
        foreach ($leaf in 'state.bin','player.json') {
            $file="$path/$leaf"
            [IO.File]::WriteAllText($file,"offline-$room-$Id")
            $locks.Add([IO.File]::Open($file,'Open','Read','None'))
        }
    }
    $start=[Diagnostics.ProcessStartInfo]::new($exe)
    $start.UseShellExecute=$false
    $start.CreateNoWindow=$true
    $start.WindowStyle='Hidden'
    $start.WorkingDirectory=$folder
    $start.Environment['LOCALAPPDATA']=$path
    $start.RedirectStandardError=$true
    foreach ($arg in '--player-id',$Id,'--profile-root',$profiles,'--sync',$mode,'--room',$room,'--port',"$port") {
        $start.ArgumentList.Add($arg)
    }
    $process=[Diagnostics.Process]::Start($start)
    $seat=@{Id=$Id;Process=$process;Trace=$process.StandardError.ReadToEndAsync();Path=$path;Hwnd=$zero
            Log="$path/BlackEngine/Games/$app/logs/player.log"}
    $seats.Add($seat)
    return $seat
}

function Journal($Seat) {
    if (![IO.File]::Exists($Seat.Log)) { return '' }
    # Do not block the player's append handle or interfere with log rotation.
    $stream=[IO.File]::Open($Seat.Log,'Open','Read','ReadWrite,Delete')
    $reader=[IO.StreamReader]::new($stream)
    try { return $reader.ReadToEnd() } finally { $reader.Dispose() }
}

function Check-InvalidOptions {
    $dir=[IO.Directory]::CreateDirectory("$run/refusals").FullName
    # The listener never accepts: an invalid option must fail before connect.
    $trapPort=[Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
    try {
        $trapPort.Start()
        $localPort=$trapPort.LocalEndpoint.Port
        $cases=@(
            @{mode='unknown';room='test';port=$localPort;error='Unsupported sync mode'}
            @{mode='frame';room='bad.room';port=$localPort;error='Invalid sync room'}
            @{mode='frame';room='test';port=65536;error='Invalid sync port'}
            if ($Sprites) { @{mode='state';room='test';port=$localPort;error='Unsupported sync mode'} }
        )
        foreach ($c in $cases) {
            $start=[Diagnostics.ProcessStartInfo]::new($exe)
            $start.UseShellExecute=$false
            $start.CreateNoWindow=$true
            $start.WindowStyle='Hidden'
            $start.WorkingDirectory=$dir
            $start.Environment['LOCALAPPDATA']=$dir
            $start.RedirectStandardError=$true
            foreach ($arg in '--player-id','p1','--profile-root',$dir,'--sync',$c.mode,'--room',$c.room,'--port',$c.port) {
                $start.ArgumentList.Add([string]$arg)
            }
            $child=[Diagnostics.Process]::Start($start)
            try {
                if (!$child.WaitForExit(5000) -or $child.ExitCode -ne 12 -or $trapPort.Pending() -or
                    $child.StandardError.ReadToEnd().Trim() -cne $c.error -or [IO.Directory]::Exists("$dir/$app")) {
                    throw "Expected an argument refusal before network or profile: $($c.error)"
                }
            } finally {
                if (!$child.HasExited) { $child.Kill(); $child.WaitForExit() }
                $child.Dispose()
            }
        }
        return $cases
    } finally { $trapPort.Stop() }
}

function Wait-Sample([int]$P1,[int]$P2,[int]$After) {
    $timer=[Diagnostics.Stopwatch]::StartNew()
    do {
        $ready=$true
        $tick=0
        foreach ($seat in $seats) {
            if ($seat.Process.HasExited) { throw "$($seat.Id) stopped during $mode input ($($seat.Process.ExitCode)): $folder" }
            $journal=Journal $seat
            $prefix="pid=$($seat.Process.Id) event=sync-"
            if ($journal -cnotmatch "$($prefix)ready value=0") { $ready=$false; break }
            $samples=[regex]::Matches($journal,"$prefix$mode value=(\d+) renderer=p1=$P1 p2=$P2 ")
            if (!$samples.Count -or [int]$samples[-1].Groups[1].Value -le $After) { $ready=$false; break }
            $tick=[Math]::Max($tick,[int]$samples[-1].Groups[1].Value)
        }
        if ($ready) { return $tick }
        Start-Sleep -Milliseconds 30
    } while ($timer.ElapsedMilliseconds -lt 15000)
    throw "Missing paired $mode inputs $P1/$P2 after $After; see $folder"
}

function Check-Trace($Seat) {
    $journal=Journal $Seat
    $prefix="pid=$($Seat.Process.Id) event="
    $exit=if ($Seat.Id -eq $end) { 0 } else { 12 }
    if ($Seat.Process.ExitCode -ne $exit -or
        ($journal -cmatch "$($prefix)sync-failed value=12") -ne ($exit -ne 0)) { throw "Wrong $($Seat.Id) exit on $end disconnect" }
    if ($journal -notmatch "$prefix$GraphicsBackend value=") { throw "Missing $GraphicsBackend renderer" }
    if ($GraphicsBackend -eq 'd3d12' -and $journal -notmatch "$($prefix)d3d12-present value=[1-9]") {
        throw "No hardware presentation: $($Seat.Log)"
    }
    $pattern="$($prefix)sync-$mode value=(\d+) renderer=p1=(\d+) p2=(\d+) phase=(\d+) pose=([0-9A-F]{8}) x=(-?\d+\.\d+) z=(-?\d+\.\d+)"
    if ($CustomDuo) { $pattern+=' p2x=(-?\d+\.\d+) p2z=(-?\d+\.\d+) score=(\d+) yaw=(-?\d+\.\d+)' }
    $pattern+='(?=\r?\n|$)'
    $rows=[regex]::Matches($journal,$pattern)
    if ($Particles) {
        $vfxRows=[regex]::Matches($journal,"$($prefix)sync-vfx value=(\d+) renderer=vfx=(\d+) hash=(\d+)(?=\r?\n|$)")
        if ($vfxRows.Count -ne $rows.Count -or $vfxRows.Count -ne [regex]::Matches($journal,"$($prefix)sync-vfx ").Count) {
            throw "Missing VFX snapshots: $($Seat.Log)"
        }
        $fxIndex=$fxTick=0
        $didReset=$false
    }
    if ($rows.Count -lt 4 -or $rows.Count -ne [regex]::Matches($journal,"$($prefix)sync-$mode ").Count) {
        throw "Missing or malformed $mode samples: $($Seat.Log)"
    }
    $prev=$right=$forward=0
    $x=$z=$Sprites ? 64.0 : 0.0
    $gemX=2.2
    $gemZ=0.0
    $taken=$false
    $held1=$held2=0
    foreach ($row in $rows) {
        $g=$row.Groups
        $tick=[int]$g[1].Value
        $d=[int]$g[2].Value
        $w=[int]$g[3].Value
        $phase=[int]$g[4].Value
        $badInput=if ($CustomDuo) { $d -notin 0,2,64,128 -or $w -notin 0,1,4 }
                  else { ($d -notin 0,2 -and !($Particles -and $d -eq 128)) -or $w -notin 0,4 -or ($mode -eq 'state' -and $w) }
        if ($tick -le $prev -or $tick-$prev -gt 30 -or (!$prev -and $tick -ne 1) -or
            $badInput) {
            throw "Invalid synchronized clock or buttons: $($row.Value)"
        }
        # Every input change is logged. Intervening unlogged ticks use the
        # previous buttons. The 2D template normalizes diagonal movement;
        # poses[6] is Y there, Z in 3D. Neither position comes from the log.
        while ($prev -lt $tick) {
            $prev++
            if ($prev -eq $tick) {
                $held1=$d
                $held2=$w
                $right=[int]($d -eq 2)
                $forward=[int]($w -eq 4)
            }
            if ($Particles) {
                if ($held1 -eq 128) {
                    $fxTick=0
                    $didReset=$true
                    $x=$z=$Sprites ? 64.0 : 0.0
                } else { ++$fxTick }
            }
            if ($Sprites) {
                $step=46.0/60
                if ($right -and $forward) { $step/=1.41421356 }
                $x=[Math]::Min(224.0,$x+$right*$step)
                $z=[Math]::Max(16.0,$z-$forward*$step)
            } elseif ($CustomDuo) {
                if ($held1 -eq 128) {
                    $x=$gemZ=0.0
                    $gemX=2.2
                    $taken=$false
                } else {
                    $x=[Math]::Min(3.1,$x+$right*0.08)
                    if (!$taken) {
                        if ($held2 -eq 1) { $gemX=[Math]::Max(-3.1,$gemX-0.08) }
                        $gemZ=[Math]::Max(-3.1,$gemZ-$forward*0.08)
                        $taken=$held1 -eq 64 -and (($gemX-$x)*($gemX-$x)+$gemZ*$gemZ -lt 0.95*0.95)
                    }
                }
            } else {
                $x=[Math]::Min(3.1,$x+$right*0.08)
                $z=[Math]::Max(-3.1,$z-$forward*0.08)
            }
        }
        $actualX=[double]$g[6].Value
        $actualZ=[double]$g[7].Value
        if ([Math]::Abs($actualX-$x) -gt 0.001 -or [Math]::Abs($actualZ-$z) -gt 0.001) { throw "Incorrect $mode movement: $($row.Value)" }
        $sample=[ordered]@{tick=$tick;p1=$d;p2=$w;phase=$phase;pose=$g[5].Value;x=$actualX;$axis=$actualZ}
        # The custom duo callback uses absolute network phase even after R.
        $clock=($Particles -and !$CustomDuo) ? $fxTick : $tick
        if ($phase -ne ($clock%360)) { throw "Wrong $mode phase: $($row.Value)" }
        if ($Particles) {
            $fg=$vfxRows[$fxIndex].Groups
            ++$fxIndex
            $sample.vfx=[int]$fg[2].Value
            $sample.vfxHash=$fg[3].Value
            if ([int]$fg[1].Value -ne $tick -or $sample.vfx -ne $fxTick -or
                ($fxTick -lt $vfxHashes.Count -and $sample.vfxHash -cne $vfxHashes[$fxTick])) {
                throw "VFX clock/hash diverged at $mode tick $tick in $($Seat.Log)"
            }
        }
        if ($CustomDuo) {
            $sample.p2x=[double]$g[8].Value
            $sample.p2z=[double]$g[9].Value
            $sample.score=[int]$g[10].Value
            $sample.yaw=[double]$g[11].Value
            if ([Math]::Abs($sample.p2x-$gemX) -gt 0.001 -or [Math]::Abs($sample.p2z-$gemZ) -gt 0.001 -or
                $sample.score -ne [int]$taken -or $sample.yaw -ne (100*[int]$taken)) {
                throw "Incorrect P2 control or pickup: $($row.Value)"
            }
        }
        [pscustomobject]$sample
    }
    if ($Particles -and (!$didReset -or $fxTick -lt 1)) { throw 'Missing synchronized particle reset or restart' }
}

function Test-Pair([string]$Mode,[string]$End) {
    $folder=[IO.Directory]::CreateDirectory("$run/$Mode-$End").FullName
    $profiles=[IO.Directory]::CreateDirectory("$folder/test slots").FullName
    $room=[guid]::NewGuid().ToString('N')
    $listener=[Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
    try { $listener.Start(); $port=$listener.LocalEndpoint.Port } finally { $listener.Stop() }
    $seats=[Collections.Generic.List[object]]::new()
    $locks=[Collections.Generic.List[IO.FileStream]]::new()
    $server=Start-Process -WindowStyle Hidden -FilePath "$PSHOME/pwsh.exe" -WorkingDirectory $folder -PassThru -ArgumentList @(
        '-NoProfile','-NonInteractive','-File',('"'+$root+'/tools/serve-sync.ps1"'),'-Port',"$port"
    ) -RedirectStandardOutput "$folder/server.log" -RedirectStandardError "$folder/server.err"
    try {
        $timer=[Diagnostics.Stopwatch]::StartNew()
        while ((Get-Content -LiteralPath "$folder/server.log" -First 1) -cne "READY ws://127.0.0.1:$port/sync") {
            if ($server.HasExited -or $timer.ElapsedMilliseconds -gt 10000) { throw "Sync server not ready: $folder" }
            Start-Sleep -Milliseconds 30
        }
        $one=Start-Seat p1
        $two=Start-Seat p2
        Show-Offscreen $one
        Show-Offscreen $two
        $t=Wait-Sample 0 0 0
        Post $one 7 # WM_SETFOCUS, sent to the child only
        Post $two 7
        if ($Particles -and !$CustomDuo) {
            # Start after at least one periodic sample. Both the input relay
            # and the state mirror must reset once, then restart at tick 1.
            $t=Wait-Sample 0 0 $t
            Post $one 256 82
            $t=Wait-Sample 128 0 $t
            Post $one 257 82
            $t=Wait-Sample 0 0 $t
        }
        Post $one 256 68 # D down
        $t=Wait-Sample 2 0 $t
        Post $two 256 87 # W down; only frame mode allows second-seat input
        $p2=if ($Mode -eq 'frame') { 4 } else { 0 }
        $t=Wait-Sample 2 $p2 $t
        Post $one 257 68
        $t=Wait-Sample 0 $p2 $t
        $hidden=$null
        if ($Mode -eq 'frame' -and $End -eq 'server') {
            # Hide with W held: both logs must transition to neutral and
            # advance another two full 30-tick intervals before resurfacing.
            Set-SeatVisibility $two $false
            $neutral=Wait-Sample 0 0 $t
            $through=Wait-Sample 0 0 ($neutral+59)
            if (!(Owned $two $two.Hwnd) -or $api::IsWindowVisible($two.Hwnd)) {
                throw 'Second player did not remain hidden'
            }
            Set-SeatVisibility $two $true
            Post $two 7
            Post $two 257 87
            Post $two 256 87
            $t=Wait-Sample 0 4 $through
            $hidden=[ordered]@{neutral=$neutral;through=$through;restoredInput=$t}
        }
        Post $two 257 87
        $t=Wait-Sample 0 0 $t
        if ($CustomDuo) {
            # R resets both actors. Hold Space at the origin while P2 moves
            # left for >16 ticks: capture at 2.2 - 16*0.08 = 0.92 must
            # freeze the gem and score exactly once, on both players.
            Post $one 256 82
            $t=Wait-Sample 128 0 $t
            Post $one 257 82
            $t=Wait-Sample 0 0 $t
            Post $one 256 32
            $t=Wait-Sample 64 0 $t
            Post $two 256 65
            $t=Wait-Sample 64 1 $t
            $t=Wait-Sample 64 1 ($t+29)
            Post $two 257 65
            $t=Wait-Sample 64 0 $t
            Post $one 257 32
            $t=Wait-Sample 0 0 $t
        }
        # Include a periodic sample rather than relying on transitions alone.
        $checkpoint=Wait-Sample 0 0 $t
        $soak=$null
        if ($Mode -eq 'state' -and $End -eq 'server' -and $StateSoakSeconds) {
            # P2 never sends gameplay packets. Require progress on both sides
            # across the relay idle limit without sending a test keepalive.
            $elapsed=[Diagnostics.Stopwatch]::StartNew()
            $first=$checkpoint
            Write-Host "Observing passive P2 for $StateSoakSeconds seconds"
            while ($elapsed.Elapsed.TotalSeconds -lt $StateSoakSeconds) {
                Start-Sleep -Seconds 1
                $checkpoint=Wait-Sample 0 0 $checkpoint
            }
            $checkpoint=Wait-Sample 0 0 $checkpoint
            $soak=[ordered]@{elapsedMs=$elapsed.ElapsedMilliseconds;startTick=$first;endTick=$checkpoint}
        }

        if ($End -eq 'server') { $server.Kill() }
        else { Post ($End -eq 'p1' ? $one : $two) 16 } # WM_CLOSE
        foreach ($seat in $seats) {
            if (!$seat.Process.WaitForExit(15000)) { throw "$($seat.Id) hung on $End disconnect" }
        }
        $a=@(Check-Trace $one)
        $b=@(Check-Trace $two)
        # The final acknowledgement can race the disconnect. Compare the
        # entire common prefix through at least the last paired checkpoint.
        $n=[Math]::Min($a.Count,$b.Count)
        for ($i=0;$i -lt $n;$i++) {
            if (($a[$i]|ConvertTo-Json -Compress) -cne ($b[$i]|ConvertTo-Json -Compress)) {
                throw "Mismatched seats at sample $i in $folder"
            }
        }
        $last=$a[$n-1]
        $origin=$Sprites ? 64 : 0
        if ($last.tick -lt $checkpoint -or @($a.pose|Sort-Object -Unique).Count -lt 2) { throw 'Missing paired gameplay progression' }
        if ($CustomDuo) {
            $split=$a[0..($n-1)] | Where-Object { $_.p1 -eq 2 -and $_.p2 -eq 4 -and $_.x -gt 0 -and
                $_.z -eq 0 -and $_.p2x -eq 2.2 -and $_.p2z -lt 0 }
            if (!$split -or $last.score -ne 1 -or $last.yaw -ne 100 -or $last.p2x -ne 0.92 -or $last.p2z -ne 0) {
                throw 'Missing independent slot movement or capture'
            }
        } elseif ($last.x -le $origin -or ($last.$axis -lt $origin) -ne ($Mode -eq 'frame')) {
            throw 'Missing paired gameplay movement'
        }
        $a|ConvertTo-Json -Depth 4|Set-Content -LiteralPath "$folder/p1.json"
        $b|ConvertTo-Json -Depth 4|Set-Content -LiteralPath "$folder/p2.json"
    } finally {
        foreach ($seat in $seats) {
            $p=$seat.Process
            if (!$p.HasExited) { $p.Kill(); $p.WaitForExit() }
            $seat.Trace.GetAwaiter().GetResult() | Set-Content -LiteralPath "$folder/$($seat.Id).stderr"
            $seat.Exit=$p.ExitCode
            $seat.Child=$p.Id
            $p.Dispose()
        }
        if (!$server.HasExited) { $server.Kill() }
        $server.WaitForExit()
        $server.Dispose()
        foreach ($lock in $locks) { $lock.Dispose() }
    }
    foreach ($seat in $seats) {
        foreach ($leaf in 'state.bin','player.json') {
            $path="$($seat.Path)/$leaf"
            if ($End -eq 'server' ? [IO.File]::Exists($path) : [IO.File]::ReadAllText($path) -cne "offline-$room-$($seat.Id)") {
                throw "Online session modified offline state: $path"
            }
        }
    }
    Write-Host "PASS $Mode $End matched=$n tick=$($last.tick) exits=$($one.Exit),$($two.Exit)"
    [ordered]@{mode=$Mode;disconnect=$End;port=$port;p1=$one.Child;p2=$two.Child;exit1=$one.Exit;exit2=$two.Exit
        paired=$n;last=$last;hiddenP2=$hidden;soak=$soak;profiles=($End -eq 'server' ? 'absent' : 'locked-unchanged')}
}

$refused=@(Check-InvalidOptions)
$modes=($Sprites -or $CustomDuo) ? @('frame') : @('frame','state')
$results=foreach ($mode in $modes) {
    foreach ($end in 'p1','p2','server') { Test-Pair $mode $end }
}
if ($results.Count -ne 3*$modes.Count -or (Get-FileHash -LiteralPath $exe).Hash -cne $sha) { throw 'Unexpected run count or changed executable' }
$report=[ordered]@{format='be.sync-players/1';template=$template;customDuo=[bool]$CustomDuo;applicationId=$app;backend=$GraphicsBackend;sha256=$sha;refused=$refused;results=$results}
if ($Particles) { $report.particles=[ordered]@{canvas=[bool]$Sprites;referenceTicks=$vfxHashes.Count;resetVerified=$true} }
$report |
    ConvertTo-Json -Depth 6 | Set-Content -LiteralPath "$run/report.json"
"Verified $run/report.json"
