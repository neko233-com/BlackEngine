#requires -Version 7.5
# Compare a running player's code changes against a separate G0 replay with
# equivalent logical inputs. Both use --verify (hidden HWND, no desktop input).
param([ValidateSet('demo2d','demo3d')][string]$Template='demo3d',
      [ValidateSet('d3d12','wgl')][string]$GraphicsBackend='d3d12')
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/read-frame.ps1"
. "$PSScriptRoot/renderer-probe.ps1"
$root=(Get-Item "$PSScriptRoot/../..").FullName
$profile=[IO.Directory]::CreateDirectory("$root/build/graph-preview/$([guid]::NewGuid().ToString('N'))").FullName
$project="$profile/game"
$native="$profile/native"
$dir=[IO.Directory]::CreateDirectory("$profile/proof").FullName
Write-Host "Framework reload evidence=$dir"
& "$root/tools/new-framework-game.ps1" -Project $project -Template $Template *> "$dir/create.log"
$sprites=$Template -eq 'demo2d'

# Persist a real fw.InputPlayer (nested actions, binding, press history).
# D initially moves left; a fully charged D moves right. The only file edited
# while playing is the vendored input.wang, never gameplay.wang or upstream.
$entry="$project/src/gameplay.wang"
$owner=$sprites ? 'p' : 'session'
$code=[IO.File]::ReadAllText($entry)
$setup=@'
const controls = fw.InputPlayerNew();
    Assert(fw.InputMaskBind(controls.actions, 2, "right"));
    return new Session { controls: controls,
'@
$logic=@"
const actions = $owner.controls.actions;
    Assert(fw.InputMaskFrame(actions, ticks, physical));
    var keys = fw.InputMaskSwap(physical, 1, 2);
    if (physical == 2 && fw.InputCharge(actions, "right", 16) == 1000) { keys = physical; }
"@
$source=$code.Replace('pub class Session {','pub class Session { controls: fw.InputPlayer;').
    Replace('return new Session {',$setup).Replace('const keys = fw.InputMaskSwap(physical, 1, 2);',$logic)
if (!$source.Contains($setup) -or !$source.Contains($logic)) { throw 'Unexpected gameplay fixture' }
[IO.File]::WriteAllText($entry,$source)
$module="$project/vendor/Framework233-BlackEngine/src/input.wang"
$original=[IO.File]::ReadAllText($module)
$fast=$original.Replace('if (held >= ticks) { return 1000; }','if (held >= ticks - 7) { return 1000; }')
$breaking=$fast.Replace('pub class Actions {','pub class Actions { incompatible: int64;')
if ($fast -ceq $original -or $breaking -ceq $fast) { throw 'Unexpected Framework233 fixture' }

& "$root/tools/player.ps1" windows -Project $project -PreviewOnly -WatchCode -GraphicsBackend $GraphicsBackend -OutDir $native *> "$dir/build.log"
$exe="$native/LivePlayer.exe"
$exeHash=(Get-FileHash -LiteralPath $exe).Hash
$initial=Get-Content -LiteralPath "$native/source.json" -Raw | ConvertFrom-Json
$generations=[Collections.Generic.List[object]]::new()
function Switch-Input([int]$Gen,[string]$Text,[string]$Before) {
    [IO.File]::WriteAllText($module,$Text)
    $layout=& "$root/tools/reload-schema.ps1" -Source "$project/src" -PackageRoot $project
    $timer=[Diagnostics.Stopwatch]::StartNew()
    $rejected=$false
    try {
        & "$root/tools/build-reload.ps1" -Project $project -NativeDir $native -Generation $Gen -ExpectedDigest $layout.Digest *> "$dir/compile-$Gen.log"
    } catch {
        if ($Gen -ne 2 -or $_.Exception.Message -notmatch 'State schema changed') { throw }
        $_.Exception.Message | Add-Content "$dir/compile-$Gen.log"
        $rejected=$true
    }
    $millis=$timer.ElapsedMilliseconds
    if ($rejected -ne ($Gen -eq 2) -or $rejected -ne ($layout.Schema -cne $initial.schema) -or
        ($Gen -eq 3) -ne ($layout.Digest -ceq $initial.digest)) { throw "Wrong reload decision at G$Gen" }
    $active=$rejected ? 1 : $Gen
    $dll=Get-Item -LiteralPath "$native/game-$active.dll"
    $hash=(Get-FileHash -LiteralPath $dll.FullName).Hash.ToLowerInvariant()
    if (($rejected -and [IO.Path]::Exists("$native/game-$Gen.dll")) -or
        [IO.File]::ReadAllText("$native/code.ready") -cne "BEC1:$($active):$hash") { throw "Wrong published module at G$Gen" }
    if ((Read-Frame "generation-$Gen") -cne $Before -or
        [IO.File]::ReadAllText("$native/code.status") -cne "accepted:$active") { throw "Frame or activation mismatch at G$Gen" }
    $proc.Refresh()
    $loaded=@($proc.Modules | Where-Object { $_.ModuleName -cmatch '^game-[0-9]+\.dll$' })
    if ($loaded.Count -ne 1 -or $loaded[0].FileName -ine $dll.FullName) { throw "Unexpected loaded module at G$Gen" }
    $generations.Add([ordered]@{generation=$Gen;compiledMs=$millis;schemaRejected=$rejected;active=$active;dllHash=$hash;digest=$layout.Digest})
}

$frameWidth,$frameHeight=960,540
$frame=[byte[]]::new($frameWidth*$frameHeight*4)
$game=$true
$reference=@{}
function Replay([bool]$Live) {
    $name=$Live ? 'live' : 'reference'
    $metrics=[Collections.Generic.List[object]]::new()
    $states=@{}
    $start=[Diagnostics.ProcessStartInfo]::new($exe,'--verify')
    $start.UseShellExecute=$false
    $start.CreateNoWindow=$true
    $start.WindowStyle='Hidden'
    $start.RedirectStandardInput=$start.RedirectStandardOutput=$start.RedirectStandardError=$true
    $start.Environment['LOCALAPPDATA']=[IO.Directory]::CreateDirectory("$profile/$name").FullName
    $proc=[Diagnostics.Process]::Start($start)
    $trace=$proc.StandardError.ReadToEndAsync()
    $processId=$proc.Id
    try {
        $null=Read-Frame open 0
        $null=Read-Frame focus 65
        if ($sprites) {
            # Let the enemy list fill before migration.
            foreach ($i in 1..4) { $null=Read-Frame "wait-$i" -ElapsedNs 133333334 }
        } else {
            # Mirrored A moves to the right, then Space collects the first target.
            $null=Read-Frame move -VirtualKey 65 -Press
            foreach ($i in 1..3) { $null=Read-Frame "right-$i" -ElapsedNs 133333334 }
            $null=Read-Frame stop -VirtualKey 65
            $null=Read-Frame space -VirtualKey 32 -Press
            $null=Read-Frame pick -ElapsedNs 16666667
            $null=Read-Frame release -VirtualKey 32
        }
        # Physical D stays held in the live run. In the frozen reference,
        # switch between D and A to reproduce the expected logical movement.
        $key=0
        foreach ($n in 1..16) {
            $expected=(!$Live -and $n -in 9,10,16) ? 65 : 68
            if ($expected -ne $key) {
                if ($key) { $null=Read-Frame "up-$n" -VirtualKey $key }
                $key=$expected
                $null=Read-Frame "down-$n" -VirtualKey $key -Press
            }
            $image=Read-Frame "hold-$n" -ElapsedNs 16666667 -Png:($Live -and $n -in 8,9,10,11,15,16)
            if (!$Live) { $reference[$n]=$image; continue }
            if ($image -cne $reference[$n]) { throw "GPU differs from equivalent G0 movement at held tick $n" }
            switch ($n) {
                8 { Switch-Input 1 $fast $image }       # charge at 9 instead of 16
                9 { Switch-Input 2 $breaking $image }   # must retain G1
                10 { Switch-Input 3 $original $image }  # back to 16, without losing the hold
            }
        }
        $proc.StandardInput.Close()
        if (!$proc.WaitForExit(10000) -or $proc.ExitCode) { throw 'Native player did not exit cleanly' }
        $playerLog=$trace.GetAwaiter().GetResult()
        $renderer=Get-PlayerRenderer $playerLog $GraphicsBackend
        Get-GameTrace 0
    } finally {
        if (!$proc.HasExited) { $proc.Kill(); $proc.WaitForExit() }
        $trace.GetAwaiter().GetResult() | Set-Content -LiteralPath "$dir/$name-renderer.txt"
        $metrics | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath "$dir/$name-frames.json"
        $proc.Dispose()
    }
    $offset=0
    foreach ($n in 1..16) {
        $right=$n -in 9,10,16
        $offset+=($right ? 1 : -1)
        $s=$states["hold-$n"]
        $x=$sprites ? (64+$offset*46/60) : (1.92+$offset*0.08)
        if ($s.buttons -ne ((!$Live -and $right) ? 1 : 2) -or $s.ticks -ne 1 -or [math]::Abs($s.x-$x) -gt 0.001) {
            throw "Wrong input or coordinate at $name/$n"
        }
        if ($sprites) {
            if ($s.tick -ne 32+$n -or !$s.enemies) { throw "Lost 2D state at $name/$n" }
        } elseif ($s.phase -ne 25+$n -or $s.score -ne 1 -or $s.targetYaw -ne 100) {
            throw "Lost 3D state at $name/$n"
        }
    }
    [ordered]@{pid=$processId;readbacks=$metrics.Count;adapter=$renderer.Adapter;backend=$renderer.Backend}
}

$baseline=Replay $false
$result=Replay $true
if ($baseline.adapter -cne $result.adapter -or (Get-FileHash -LiteralPath $exe).Hash -cne $exeHash -or
    [IO.File]::ReadAllText($entry) -cne $source -or $generations.Count -ne 3 -or
    ($reference.Values | Sort-Object -Unique).Count -lt 8) { throw 'Unexpected reference or live build change' }
$summary=[ordered]@{format='be.framework-reload/1';template=$Template;exeHash=$exeHash;live=$result
    reference=$baseline;matchingGpuFrames=16;generations=$generations}
$summary | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath "$dir/summary.json"
"PASS: $Template $GraphicsBackend pid=$($result.pid) held D through G1, rejected G2 and G3 recovery; 16 matching GPU frames. $dir"
