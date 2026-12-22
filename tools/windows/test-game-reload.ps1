#requires -Version 7.5
# End-to-end probe of an official gameplay project. Real native EXE and DLLs,
# one hidden HWND, no install, no global input and no shared profile.
param([Parameter(Mandatory)][string]$Project,[switch]$Particles)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/read-frame.ps1"
$root=(Get-Item "$PSScriptRoot/../..").FullName
. "$root/scripts/guard.ps1"
$sessionId=[guid]::NewGuid().ToString('N')
$session=(New-Item -ItemType Directory -Path "$root/build/graph-preview/$sessionId").FullName
$marker="$session/.be-reload-owner"
[IO.File]::WriteAllText($marker,$sessionId)
$dir=[IO.Directory]::CreateDirectory("$session/proof").FullName
$native="$session/native"
$lease=New-BeRunCache
$released=$true
try {
$profile=$lease.FullName
$work=[IO.Directory]::CreateDirectory("$profile/project").FullName
"Reload evidence=$dir"
$projectPath=(Get-Item -LiteralPath $Project).FullName
foreach ($item in 'src','assets','player.settings.json','game.settings.json','blackengine.project.json') {
    Copy-Item -Recurse -LiteralPath "$projectPath/$item" -Destination $work
}
$settings=Get-Content -LiteralPath "$work/game.settings.json" -Raw | ConvertFrom-Json
if ($settings.speed -ne 1 -or $settings.palette -ne 0 -or $settings.width -lt $settings.height) {
    throw 'Use a fresh official gameplay project with landscape orientation, speed=1, palette=0'
}
$meta=Get-Content -LiteralPath "$work/blackengine.project.json" -Raw | ConvertFrom-Json
$sprites=$meta.template -ceq 'demo2d'
if ($Particles) {
    if ($sprites) { throw 'The particle reload scenario requires the 3D gameplay template' }
    if ((Get-Item -LiteralPath "$work/assets" -Force).LinkType -or [IO.Path]::Exists("$work/assets/particles.json")) {
        throw 'Use a fresh 3D template with no particle settings'
    }
    # Canvas magenta over the left edge gives the probe a distinct marker,
    # independent of pickups, camera, palette and the DLL's movement factor.
    $emitter=[ordered]@{format='blackengine.particles/1';enabled=$true;canvas=$true;seed=233;count=48
        life=18;interval=6;x=-3300;y=0;z=0;rgb='FF00FF'}
    $emitter | ConvertTo-Json | Set-Content -LiteralPath "$work/assets/particles.json" -Encoding utf8NoBOM
    Copy-Item -LiteralPath "$work/assets/particles.json" -Destination $dir
}
$id=(& "$root/tools/player-identity.ps1" -Project $work -RequireGraph).applicationId
$source="$work/src/gameplay.wang"
$original=[IO.File]::ReadAllText($source)
$factor=if ($sprites) { 'ticks * p.speed' } else { 'ticks * session.speed' }
if (!$original.Contains($factor)) { throw 'Expected the original reference gameplay source' }
$bad=if ($sprites) { $original.Replace('p.Sprites(width, height);','p.Sprites(width, height); p.batch.Clear();') }
     else { $original.Replace('Assert(count <= 15);','Assert(count <= 15); session.poses.Clear(); return;') }
if ($bad -ceq $original) { throw 'Expected a reference frame writer' }

& "$root/tools/player.ps1" windows -PreviewOnly -WatchCode -Project $work -OutDir $native
$exe="$native/LivePlayer.exe"
if ($LASTEXITCODE -or ![IO.File]::Exists($exe)) { throw 'Code preview build failed' }
$exeHash=(Get-FileHash -LiteralPath $exe).Hash
# A code DLL cannot change constants owned by the running native host.
$config="$work/gamepad.settings.json"
[IO.File]::WriteAllText($config,'{"format":"be.gamepad/1","south":0}')
try {
    & "$root/tools/build-reload.ps1" -Project $work -NativeDir $native -Generation 1
    throw 'Stale gamepad bindings accepted for code reload'
} catch {
    if (!$_.Exception.Message.Contains('Gamepad bindings changed; restart preview')) { throw }
}
if (Test-Path -LiteralPath "$native/code.ready") { throw 'Invalid reload was published' }
# Explicit default is equivalent to a missing file for subsequent generations.
[IO.File]::WriteAllText($config,'{"format":"be.gamepad/1","south":64}')
$keyboard="$work/keyboard.settings.json"
[IO.File]::WriteAllText($keyboard,'{"format":"be.keyboard/1","KeyD":0,"KeyJ":2}')
try {
    & "$root/tools/build-reload.ps1" -Project $work -NativeDir $native -Generation 1
    throw 'Stale keyboard bindings accepted for code reload'
} catch {
    if (!$_.Exception.Message.Contains('Keyboard bindings changed; restart preview')) { throw }
}
if (Test-Path -LiteralPath "$native/code.ready") { throw 'Invalid keyboard reload was published' }
[IO.File]::WriteAllText($keyboard,'{"format":"be.keyboard/1","KeyD":2,"KeyJ":0}')
$Game=$true
$metrics=[Collections.Generic.List[object]]::new()
$states=@{}
$times=[ordered]@{}
$frameWidth=960
$frameHeight=540
$frame=[byte[]]::new($frameWidth*$frameHeight*4)
$key=[Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
[IO.File]::WriteAllBytes("$profile/public.der",$key.ExportSubjectPublicKeyInfo())
function Switch-Assets([int]$Version,[int]$Speed,[int]$Palette) {
    $settings.speed=$Speed
    $settings.palette=$Palette
    $settings | ConvertTo-Json | Set-Content -LiteralPath "$work/game.settings.json"
    & "$root/tools/publish-bundle.ps1" -Project $work -Signer $key -Version $Version -OutDir "$profile/feed" -CookCache "$profile/cooked"
    & "$root/tools/update-bundle.ps1" -ApplicationId $id -Cache "$profile/BlackEngine/Player" -PublicKey "$profile/public.der" -SourceDir "$profile/feed" -Bucket 0 -Sprites:$sprites -Particles:$Particles
}
function Compile([int]$Gen,[string]$Text) {
    [IO.File]::WriteAllText($source,$Text)
    $timer=[Diagnostics.Stopwatch]::StartNew()
    & "$root/tools/build-reload.ps1" -Project $work -NativeDir $native -Generation $Gen
    $times["generation$Gen"]=$timer.ElapsedMilliseconds
    $hash=(Get-FileHash -LiteralPath "$native/game-$Gen.dll").Hash.ToLowerInvariant()
    if ([IO.File]::ReadAllText("$native/code.ready") -cne "BEC1:$($Gen):$hash") { throw "Unpublished generation $Gen" }
}
function Marker([string]$Text) {
    [IO.File]::WriteAllText("$native/temp",$Text)
    [IO.File]::Move("$native/temp","$native/code.ready",$true)
}
function Trial([string]$Tag,[string]$Status,[string]$Previous) {
    if ((Read-Frame $Tag) -cne $Previous -or [IO.File]::ReadAllText("$native/code.status") -cne $Status) {
        throw "Frame/state changed on $Tag or missing $Status"
    }
}
function Confirm-Loaded([int]$Gen) {
    $proc.Refresh()
    $dlls=@($proc.Modules | Where-Object { $_.ModuleName -cmatch '^game-[0-9]+\.dll$' })
    if ($dlls.Count -ne 1 -or $dlls[0].FileName -ine (Get-Item "$native/game-$Gen.dll").FullName) {
        throw "Unexpected module residency at $Gen"
    }
}
function Confirm-State([string]$Tag,[int]$Steps) {
    $s=$states[$Tag]
    if ($sprites) {
        if ($s.tick -ne (32+$Steps) -or !$s.enemies -or [math]::Abs($s.x-(64-$Steps*46/60)) -gt 0.001) {
            throw "2D migration failed at $Tag"
        }
    } elseif ($s.score -ne 1 -or $s.targetYaw -ne 100 -or [math]::Abs($s.x-(24-$Steps)*0.08) -gt 0.001) {
        throw "3D migration failed at $Tag"
    }
}
function Confirm-Particles {
    # The 3D emitter follows the host clock and BE4 speed, not multipliers
    # injected into gameplay.wang. Readbacks without time must not age it.
    $ticks=@{open=0;focus=0;d=0;right1=8;right2=16;right3=24;stop=24;space=24;pick=25;release=25;left=25
        before=27;migrate=27;twice=29;digest=29;missing=29;hardlink=29;binary=29;overflow=29;malformed=29
        trial=29;stale=29;retained=31;night=31;tuned=34;recovery=34;triple=37;reset=38}
    # Independent VFX1 integer oracle. Fold each submitted burst into the
    # history chain, then seed/capacity/time/population and only live bursts.
    $rows=[regex]::Matches($playerLog,'(?m)^VFX tick=(\d+) active=(\d+) canvas=1 hash=(\d+)\r?$')
    if ($rows.Count -ne $metrics.Count -or $rows.Count -ne $ticks.Count) { throw 'Missing Canvas readbacks' }
    for ($i=0;$i -lt $rows.Count;++$i) {
        $entry=$metrics[$i]
        $tag=$entry.tag
        if (!$ticks.ContainsKey($tag)) { throw "Unexpected particle frame $tag" }
        $t=$ticks[$tag]
        $events=@()
        $live=@()
        for ($birth=1;$birth -le $t;$birth+=6) {
            $burst=$birth,1,-3300,0,0,48,18,0xff00ff
            $events+=$burst
            if ($birth+18 -gt $t) { $live+=$burst }
        }
        $active=48*($live.Count/8)
        $hash=1L
        foreach ($part in ($events+@(233,4096,$t,$active)+$live)) {
            $hash=($hash*65537+[long]$part)%2147483647
            if ($hash -lt 0) { $hash+=2147483647 }
        }
        $g=$rows[$i].Groups
        if ([int]$g[1].Value -ne $t -or [int]$g[2].Value -ne $active -or [long]$g[3].Value -ne $hash) {
            throw "Emitter mismatch at $tag : $($rows[$i].Value)"
        }
        $entry.vfx=[ordered]@{tick=$t;active=$active;hash=$hash}
        if ($tag -in 'open','before','twice','retained','night','triple','reset') {
            # Canvas x=-330 px relative to the center of a 960x540 frame.
            # The left marker stays away from both the day and night meshes.
            $bmp=[Drawing.Bitmap]::new("$dir/$tag.png")
            $colored=0
            try {
                for ($y=30;$y -lt 290;$y++) {
                    for ($x=10;$x -lt 220;$x++) {
                        $c=$bmp.GetPixel($x,$y)
                        if ($c.R -gt 150 -and $c.B -gt 150 -and $c.G -lt 70) { $colored++ }
                    }
                }
            } finally { $bmp.Dispose() }
            if ($t ? ($colored -lt 30) : ($colored -ne 0)) { throw "Bad particle pixels at $tag : $colored" }
            $entry.vfx.pixels=$colored
        }
    }
    "Canvas verified: $($rows.Count) particle clock/hash samples through tick 38"
}
$start=[Diagnostics.ProcessStartInfo]::new($exe,'--verify')
$start.Environment['LOCALAPPDATA']=$profile
$start.UseShellExecute=$false
$start.CreateNoWindow=$true
$start.KillOnParentExit=$true
$start.RedirectStandardInput=$start.RedirectStandardOutput=$start.RedirectStandardError=$true
$proc=[Diagnostics.Process]::Start($start)
$released=$false
$trace=$proc.StandardError.ReadToEndAsync()
try {
    $null=Read-Frame open 0 -Png:$Particles
    $null=Read-Frame focus 65
    if ($sprites) {
        # Spawn a real enemy before transfer so the list is non-empty.
        foreach ($i in 1..4) { $null=Read-Frame "wait$i" -ElapsedNs 133333334 }
    } else {
        # Collect the first beacon. Preserve both score and target flags.
        $null=Read-Frame d -VirtualKey 68 -Press
        foreach ($i in 1..3) { $null=Read-Frame "right$i" -ElapsedNs 133333334 }
        $null=Read-Frame stop -VirtualKey 68
        $null=Read-Frame space -VirtualKey 32 -Press
        $null=Read-Frame pick -ElapsedNs 16666667
        $null=Read-Frame release -VirtualKey 32
    }
    $null=Read-Frame left -VirtualKey 65 -Press
    Switch-Assets 1 2 0
    $before=Read-Frame before -ElapsedNs 16666667 -Png
    Compile 1 ($original.Replace($factor,"$factor * 2"))
    Trial migrate accepted:1 $before
    Confirm-Loaded 1
    $after=Read-Frame twice -ElapsedNs 16666667 -Png
    if ($before -ceq $after) { throw 'No GPU change after reload' }
    $first="$native/game-1.dll"
    $digest=(Get-FileHash -LiteralPath $first).Hash.ToLowerInvariant()
    Copy-Item -LiteralPath $first -Destination "$native/game-2.dll"
    Marker ("BEC1:2:"+('0'*64))
    Trial digest rejected:2 $after
    Marker "BEC1:3:$digest"
    Trial missing rejected:3 $after
    $null=New-Item -ItemType HardLink -Path "$native/game-4.dll" -Target "$native/game-2.dll"
    Marker "BEC1:4:$digest"
    Trial hardlink rejected:4 $after
    [IO.File]::WriteAllText("$native/game-5.dll",'not a module')
    Marker ('BEC1:5:'+(Get-FileHash -LiteralPath "$native/game-5.dll").Hash.ToLowerInvariant())
    Trial binary rejected:5 $after
    Marker "BEC1:4294967302:$digest"
    Trial overflow rejected:5 $after
    Marker "BEC1:2147483647:$digest "
    Trial malformed rejected:2147483647 $after
    Marker ('BEC1:5:'+(Get-FileHash -LiteralPath "$native/game-5.dll").Hash.ToLowerInvariant())
    Compile 6 $bad
    Trial trial rejected:6 $after
    Marker "BEC1:1:$digest"
    Trial stale rejected:1 $after
    Confirm-Loaded 1
    $retained=Read-Frame retained -ElapsedNs 16666667 -Png:$Particles
    Switch-Assets 2 3 1
    $night=Read-Frame night -Png
    if ($retained -ceq $night) { throw 'Missing GPU palette change' }
    $tuned=Read-Frame tuned -ElapsedNs 16666667
    Compile 7 ($original.Replace($factor,"$factor * 3"))
    Trial recovery accepted:7 $tuned
    Confirm-Loaded 7
    $fixed=Read-Frame triple -ElapsedNs 16666667 -Png
    if ($fixed -ceq $tuned) { throw 'No GPU change after recovery' }
    Remove-Item -LiteralPath "$profile/BlackEngine/Player/active.bepack"
    $null=Read-Frame reset -ElapsedNs 16666667 -Png:$Particles
    $proc.StandardInput.Close()
    if (!$proc.WaitForExit(10000) -or $proc.ExitCode) { throw 'Code preview did not exit cleanly' }
    $playerLog=$trace.GetAwaiter().GetResult()
    if ($playerLog -notmatch 'CODE rejected:6 trial ' -or $playerLog -notmatch 'CODE rejected:1 stale' -or
        $playerLog -notmatch 'BE4 commits=2' -or (Get-FileHash -LiteralPath $exe).Hash -cne $exeHash) {
        throw 'Missing migration trace or rebuilt executable'
    }
    Get-GameTrace 0
    Confirm-State before 2
    Confirm-State migrate 2
    Confirm-State twice 6
    Confirm-State stale 6
    Confirm-State retained 10
    Confirm-State night 10
    Confirm-State tuned 16
    Confirm-State recovery 16
    Confirm-State triple 25
    Confirm-State reset 28
    if ($Particles) { Confirm-Particles }
    $times | ConvertTo-Json | Set-Content "$dir/timing.json"
    "Reload verified: $($meta.template) pid=$($proc.Id) readbacks=$($metrics.Count) evidence=$dir"
} finally {
    if (!$proc.HasExited) { $proc.Kill($true) }
    $released=$proc.WaitForExit(5000)
    if (!$released -or !$trace.Wait(5000)) { throw 'Reload probe shutdown timed out' }
    $trace.GetAwaiter().GetResult() | Set-Content "$dir/renderer.txt"
    $metrics | ConvertTo-Json -Depth 4 | Set-Content "$dir/frames.json"
    $key.Dispose()
    $proc.Dispose()
}
} finally {
    if ($released) {
        Close-BeRunCache $lease
        # Only this run's known generated files are disposable. Retain the
        # evidence and leave any unknown or linked directory untouched.
        if ([IO.Directory]::Exists($native) -and
            !(Get-Item -LiteralPath "$root/build" -Force).LinkType -and
            !(Get-Item -LiteralPath "$root/build/graph-preview" -Force).LinkType -and
            !(Get-Item -LiteralPath $session -Force).LinkType -and
            !(Get-Item -LiteralPath $native -Force).LinkType -and
            !(Get-Item -LiteralPath $marker -Force).LinkType -and
            [IO.File]::ReadAllText($marker) -ceq $sessionId) {
            foreach ($item in Get-ChildItem -LiteralPath $native -Force -File) {
                if ($item.Name -cmatch '^(LivePlayer\.exe|game-[0-9]+\.dll|code\.(status|ready)|source\.json|compile\.lock|temp)$' -and
                    (!$item.LinkType -or $item.LinkType -eq 'HardLink')) {
                    Remove-Item -LiteralPath $item.FullName -Force
                }
            }
            if (![IO.Directory]::GetFileSystemEntries($native).Length) { [IO.Directory]::Delete($native) }
        }
    } else {
        $lease.Lease.Dispose()
        Write-Warning 'Deferred reload cleanup after a shutdown failure'
    }
}
