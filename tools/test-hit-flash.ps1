#requires -Version 7.5
# Real WGL sprite readback, with only the encounter scripted in a disposable project.
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$run=[IO.Directory]::CreateDirectory("$PSScriptRoot/../build/preview/$([guid]::NewGuid().ToString('N'))").FullName
$project="$run/Hit Flash"
$dir="$run/native"
"Evidence: $dir"
$null=& "$PSScriptRoot/templates.ps1" -Action Create -Id demo2d -ScenePreset gameplay -Project $project
$file="$project/src/gameplay.wang"
$original=[IO.File]::ReadAllBytes($file)
$body=[Text.Encoding]::UTF8.GetString($original)
$startAnchor='state: game.NewState()'
$stepAnchor='p.state = game.Step(p.state, input, 1.0 / 60.0);'
foreach ($anchor in 'import "Rules.wang" as game;',$startAnchor,$stepAnchor) {
    if ($body.Split($anchor,[StringSplitOptions]::None).Length -ne 2) { throw "Review fixture hook: $anchor" }
}
# Top row survives; bottom row dies outside the 20-unit gem magnet radius.
# The far-right control is never targeted.
# Keep the real Step, world, sprite batch, reset path and assets unchanged.
$body=$body.Replace($startAnchor,'state: encounter()').Replace($stepAnchor,@'
if (p.state.frames == 0 || p.state.frames == 7) {
                    var target: int32 = 0;
                    while (target < p.state.enemies.Len()) {
                        const e = p.state.enemies.Get(target);
                        if (e.x < 130.0) {
                            p.state.bullets.Push(new game.Bullet { x: e.x, y: e.y, vx: 0.0, vy: 0.0, life: 1 });
                        }
                        target += 1;
                    }
                }
                p.state = game.Step(p.state, input, 1.0 / 60.0);
'@)
$body+=@'

fn encounter() -> game.GameState {
    const s = game.NewState();
    s.orbs = 0;
    var k: int64 = 0;
    while (k < 3) {
        const x = 30.0 + (k as float64) * 40.0;
        s.enemies.Push(new game.Enemy { x: x, y: 45.0, kind: k, hp: 2, hp_max: 2, cd: 0, flash: 0, uid: 0 });
        s.enemies.Push(new game.Enemy { x: x, y: 85.0, kind: k, hp: 1, hp_max: 1, cd: 0, flash: 0, uid: 0 });
        k += 1;
    }
    s.enemies.Push(new game.Enemy { x: 140.0, y: 45.0, kind: 0, hp: 2, hp_max: 2, cd: 0, flash: 0, uid: 0 });
    return s;
}
'@
try {
    [IO.File]::WriteAllText($file,$body)
    & "$PSScriptRoot/player.ps1" windows -Project $project -OutDir $dir -GraphicsBackend wgl -PreviewOnly
} finally { [IO.File]::WriteAllBytes($file,$original) }

. "$PSScriptRoot/windows/read-frame.ps1"
$Game=$true
$frameWidth,$frameHeight=960,540
$frame=[byte[]]::new($frameWidth*$frameHeight*4)
$metrics=[Collections.Generic.List[object]]::new()
$states=@{}
$start=[Diagnostics.ProcessStartInfo]::new("$dir/LivePlayer.exe",'--verify')
$start.UseShellExecute=$false
$start.WorkingDirectory=$dir
$start.CreateNoWindow=$true
$start.WindowStyle='Hidden'
$start.RedirectStandardInput=$start.RedirectStandardOutput=$start.RedirectStandardError=$true
$start.Environment['LOCALAPPDATA']=[IO.Directory]::CreateDirectory("$dir/profile").FullName
$proc=[Diagnostics.Process]::Start($start)
try {
    $trace=$proc.StandardError.ReadToEndAsync()
    $null=Read-Frame initial 0
    $null=Read-Frame tick-0 65 -Png
    $hit=Read-Frame tick-1 -ElapsedNs 16666667 -Png
    $null=Read-Frame blur 70
    $paused=Read-Frame paused -ElapsedNs 4000000000 -Png
    $null=Read-Frame resume 65
    foreach ($tick in 2..8) { $null=Read-Frame "tick-$tick" -ElapsedNs 16666667 -Png }
    # Reset during the second lethal flash. This also supplies a clean background.
    $null=Read-Frame reset-down -VirtualKey 82 -Press
    $null=Read-Frame reset-up -VirtualKey 82
    $null=Read-Frame reset -ElapsedNs 16666667 -Png
    $proc.StandardInput.Close()
    if (!$proc.WaitForExit(8000) -or $proc.ExitCode) { throw 'WGL hit flash player failed' }
} finally {
    try {
        if (!$proc.HasExited) { $proc.Kill(); $proc.WaitForExit() }
        $playerLog=$trace.GetAwaiter().GetResult()
        $playerLog | Set-Content -LiteralPath "$dir/renderer.txt"
    } finally { $proc.Dispose() }
}
Get-GameTrace 0
$metrics | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath "$dir/trace.json"
if ($playerLog -notmatch '(?m)^WGL renderer: .+' -or
    [regex]::Matches($playerLog,'(?m)^SPRITES count=\d+ width=960 height=540\r?$').Count -ne $metrics.Count) {
    throw 'Missing WGL renderer or native sprite batches'
}
if ($paused -ne $hit -or $states.paused.tick -ne 1 -or $states.reset.tick -ne 0 -or
    $states.reset.enemies -ne 0 -or $states.reset.kills -ne 0) { throw 'Pause or reset changed' }

# Sample the center of every texel against the *original* tiles, not the new
# masks. Ignore antialiased boundaries. Wings lie outside the gem and HP bar.
function Measure-Enemy([int]$Tick,[int]$Kind,[int]$X,[int]$Y,[bool]$Control) {
    $dead=!$Control -and ($Y -eq 85 -or $Tick -eq 8) -and $Tick -gt 0
    $steps=if ($dead -and $Y -eq 85) { 1 } else { $Tick }
    # Template chase uses Manhattan normalization; camera origin is (0,-19).
    $travel=@(15,10,23)[$Kind]*$steps/60/([Math]::Abs(64-$X)+[Math]::Abs(64-$Y))
    $cx=6*($X+(64-$X)*$travel)
    $cy=6*($Y+(64-$Y)*$travel-19-1+0.6*[Math]::Sin($Tick*0.14))
    $outsideGem=$solid=$normal=$white=$clear=$spill=$wings=$light=$visibleWings=0
    for ($v=0; $v -lt 32; ++$v) {
        for ($u=0; $u -lt 32; ++$u) {
            $source=$atlas.GetPixel(32*(5+$Kind)+$u,$v)
            $px=[int][Math]::Floor($cx+($u-15.5)*66/32)
            $py=[int][Math]::Floor($cy+($v-15.5)*66/32)
            $c=$bmp.GetPixel($px,$py)
            $bright=$c.R -ge 248 -and $c.G -ge 248 -and $c.B -ge 248
            # A kill leaves a 5-unit gem with white facets. Compare the rest of
            # the entire tile with the clean garden, not a count of white pixels.
            if ($dead -and $Y -eq 85 -and $Tick -ge 7 -and
                ([Math]::Abs($px-$cx) -gt 16 -or [Math]::Abs($py-($cy+6-0.6*[Math]::Sin($Tick*0.14))) -gt 16) -and
                $c.ToArgb() -ne $background.GetPixel($px,$py).ToArgb()) { ++$outsideGem }
            if ($source.A -eq 0) {
                ++$clear
                if ($bright) { ++$spill }
            } elseif ($source.A -eq 255) {
                ++$solid
                if ($bright) { ++$white }
                if ($c.ToArgb() -eq $source.ToArgb()) { ++$normal }
                if ($u -lt 7 -or $u -ge 25) {
                    ++$wings
                    $light+=$c.R+$c.G+$c.B
                    if ($c.ToArgb() -ne $background.GetPixel($px,$py).ToArgb()) { ++$visibleWings }
                }
            }
        }
    }
    if ($solid -lt 200 -or $clear -lt 200 -or !$wings) { throw "Invalid source tile: $Kind" }
    [pscustomobject]@{tick=$Tick;kind=$Kind;x=$X;y=$Y;control=$Control;dead=$dead;solid=$solid;normal=$normal
        white=$white;outsideGem=$outsideGem;clear=$clear;spill=$spill;visibleWings=$visibleWings;wingLight=[Math]::Round($light/(3*$wings),2)}
}
$atlas=[Drawing.Bitmap]::new("$project/assets/sprites.png")
$background=[Drawing.Bitmap]::new("$dir/reset.png")
try {
    $samples=foreach ($tick in 0..8) {
        $s=$states["tick-$tick"]
        $kills=if (!$tick) { 0 } elseif ($tick -eq 8) { 6 } else { 3 }
        if ($s.tick -ne $tick -or $s.kills -ne $kills -or $s.enemies -ne 7-$kills -or $s.score -ne 10*$kills) {
            throw "Unexpected combat state at tick $tick"
        }
        $bmp=[Drawing.Bitmap]::new("$dir/tick-$tick.png")
        try {
            foreach ($k in 0..2) {
                foreach ($y in 45,85) { Measure-Enemy $tick $k (30+40*$k) $y $false }
            }
            Measure-Enemy $tick 0 140 45 $true
        } finally { $bmp.Dispose() }
    }
} finally { $atlas.Dispose(); $background.Dispose() }
$samples | ConvertTo-Json | Set-Content -LiteralPath "$dir/silhouettes.json"
$previous=@{}
foreach ($p in $samples) {
    $loc="$($p.x),$($p.y)"
    $at="tick $($p.tick) at $loc"
    if ($p.spill -gt 0) { throw "White outside silhouette: $at" }
    if ($p.control -or !$p.tick -or ($p.tick -eq 7 -and !$p.dead)) {
        if ($p.normal -lt 0.95*$p.solid) { throw "Expected ordinary enemy: $at" }
    } elseif ($p.tick -le 2 -or ($p.tick -eq 8 -and $p.y -eq 45)) {
        if ($p.white -lt 0.95*$p.solid -or !$p.visibleWings) { throw "Missing white silhouette or reset left wings: $at" }
    } elseif ($p.tick -le 6) {
        if ($p.wingLight -gt $previous[$loc]-10) { throw "Expected fading wings: $at" }
    } elseif ($p.outsideGem -or $p.visibleWings) {
        throw "Lethal flash did not clear: $at"
    }
    $previous[$loc]=$p.wingLight
}
"PASS: WGL hit flash, all three silhouettes, lethal removal, fade, control, pause and reset: $dir"
