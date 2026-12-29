#requires -Version 7.5
param([switch]$WindowsPlayer,[switch]$Arcade,[switch]$TweenMatrix,[switch]$BattleMatrix)
if ($BattleMatrix) { $TweenMatrix=$true }
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$run=[IO.Directory]::CreateDirectory("$PSScriptRoot/../build/damage-test/$([guid]::NewGuid().ToString('N'))").FullName
$project="$run/伤害 飘字"
$new="$PSScriptRoot/new-damage-game.ps1"
$meta=& $new -Project $project -ApplicationId 'org.example.damage.arena' -Arcade:$Arcade | ConvertFrom-Json
foreach ($path in 'src/arsenal.wang','tests/arsenal.test.wang','tests/arcade.test.wang','ARCADE.md') {
    if ((Test-Path -LiteralPath "$project/$path") -ne $Arcade.IsPresent) { throw "Incorrect variant: $path" }
}
$plan=& "$PSScriptRoot/project-graph.ps1" -Project $project
$id=(& "$PSScriptRoot/player-identity.ps1" -Project $project -RequireGraph).applicationId
if ($id -cne 'org.example.damage.arena' -or $meta.name -cne '伤害 飘字' -or
    $meta.scene -cne 'assets/main.scene' -or $plan.Selected.scene -cne $plan.MainScene -or
    (Test-Path -LiteralPath "$project/Editor/toolbar.beui") -or !(Test-Path -LiteralPath "$project/DAMAGE.md")) {
    throw 'Unexpected project metadata, startup scene or extension'
}
$binding=& "$PSScriptRoot/stage-damage-prefab.ps1" -Project $project -SourceDirectory "$project/src"
if ([IO.File]::ReadAllText("$project/src/damage_binding.wang") -cne $binding) {
    throw 'Generated source differs from player binding'
}
$hash=(Get-FileHash -LiteralPath "$project/src/gameplay.wang").Hash
try {
    & $new -Project $project
    throw 'Overwrote an existing project'
} catch {
    if ($_.Exception.Message -ne 'Choose a new project directory') { throw }
}
if ((Get-FileHash -LiteralPath "$project/src/gameplay.wang").Hash -ne $hash -or
    (Get-ChildItem -LiteralPath $run -Force -Filter '.be-damage-*')) {
    throw 'Existing project changed or temporary project left behind'
}
& "$PSScriptRoot/templates.ps1" -Action Test -Project $project
"PASS: damage project creation, startup, seed binding, replay and tests: $project"
if (!$WindowsPlayer -and !$TweenMatrix) { return }

# The normal release probe stops before the first enemy appears. Extend
# the run on that same EXE without installing it or sending desktop input.
if ($TweenMatrix) {
    # Only the disposable test project gets the instrumented adapter, only for
    # compilation. Use real component hits and the ordinary simulation clock.
    $dir=[IO.Path]::GetFullPath("$PSScriptRoot/../build/preview/$([guid]::NewGuid().ToString('N'))/native")
    $file="$project/src/gameplay.wang"
    $original=[IO.File]::ReadAllBytes($file)
    $body='import "BMFontComp233.wang" as font;'+[char]10+[Text.Encoding]::UTF8.GetString($original)
    $body=$body.Replace('    state: game.GameState;',@'
    matrix: List<damage.Binding>;
    state: game.GameState;
'@).Replace('    return new Session { damageText:',@'
    const matrix: List<damage.Binding> = List.New();
    var kind: int64 = 0;
    while (kind < 7) {
        const m = damage.create();
        font.configure(m.pool, kind, 100);
        const col = kind % 4;
        var x = 20.0 + 40.0 * (col as float64);
        var y = 40.0;
        if (kind >= 4) { x += 20.0; y = 75.0; }
        damage.hit(m, x, y, 233);
        matrix.Push(m);
        kind += 1;
    }
    return new Session { matrix: matrix, damageText:
'@).Replace('                damage.tick(p.damageText);',@'
                damage.tick(p.damageText);
                var k: int32 = 0;
                while (k < 7) { damage.tick(p.matrix.Get(k)); k += 1; }
'@).Replace('    hud(p);',@'
    p.batch.Clear();
    draw(p, 0, 80.0, 45.0, 160.0, 90.0, INK, 1.0, 0.0);
    const names = ["RISE", "PUNCH", "ARC", "BOUNCE", "WAVE", "SHAKE", "BURST"];
    var k: int32 = 0;
    while (k < 7) {
        const m = p.matrix.Get(k);
        const anchor = m.pool.slots.Get(0);
        label(p, names.Get(k), anchor.x, anchor.y + 1.5, 3.0, WHITE);
        damage.emit(m, p.batch, 0.0, 0.0, p.w, p.h);
        k += 1;
    }
'@)
    if ($BattleMatrix) {
        $body=$body.Replace('damage.hit(m, x, y, 233);',@'
const styles = [10, 11, 10, 13, 14, 16, 22];
        const style = styles.Get(kind as int32) as int64;
        if (kind == 3) { numbers.Heal(m, x, y, 233); }
        else if (kind == 5) { numbers.CreateBattleNumText(m, x, y, style, "-233", 0, 233, false); }
        else { numbers.CreateBattleNum(m, x, y, style, 233, 0, 233, kind == 2); }
'@)
        $body=$body.Replace('["RISE", "PUNCH", "ARC", "BOUNCE", "WAVE", "SHAKE", "BURST"]',
            '["ATTACK", "MAGIC", "CRITICAL", "HEAL", "SHIELD", "DOT", "MULTI"]')
    }
    try {
        [IO.File]::WriteAllText($file,$body)
        & "$PSScriptRoot/player.ps1" windows -Project $project -OutDir $dir -GraphicsBackend wgl -PreviewOnly
    } finally { [IO.File]::WriteAllBytes($file,$original) }
} else {
    $dir="$run/windows"
    & "$PSScriptRoot/player.ps1" windows -Project $project -OutDir $dir -GraphicsBackend wgl
}
. "$PSScriptRoot/windows/read-frame.ps1"
$Game=$true
$frameWidth,$frameHeight=960,540
$frame=[byte[]]::new($frameWidth*$frameHeight*4)
$metrics=[Collections.Generic.List[object]]::new()
$states=@{}
$exe=if ($TweenMatrix) { 'LivePlayer.exe' } else { 'BlackEnginePlayer.exe' }
$start=[Diagnostics.ProcessStartInfo]::new("$dir/$exe",'--verify')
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
    if ($TweenMatrix) {
        $null=Read-Frame tick-0 65 -Png
        for ($tick=4; $tick -le 48; $tick+=4) {
            $null=Read-Frame "tick-$tick" -ElapsedNs 66666667 -Png:($tick -in 4,8,16,24,48)
        }
    } else {
        $null=Read-Frame focus 65
        for ($tick=8; $tick -le 272; $tick+=8) {
            $null=Read-Frame "tick-$tick" -ElapsedNs 133333334 -Png:($tick -in 224,232,240,248,272)
        }
    }
    if ($Arcade -and !$TweenMatrix) {
        # Same hidden HWND protocol as sprite-probe.ps1. 1/2/3 choices are
        # also exercised independently in the project adapter tests.
        $null=Read-Frame fast1 85
        $null=Read-Frame fast2 85
        $cards=Read-Frame cards 85 -Png
        if ((Read-Frame waiting 66) -ne $cards) { throw 'Card screen must pause the game' }
        $null=Read-Frame pageRight -VirtualKey 68 -Press
        $next=Read-Frame secondPage -ElapsedNs 16666667 -Png
        if ($next -eq $cards -or (Read-Frame heldRight -ElapsedNs 16666667) -ne $next) {
            throw 'Expected exactly one page change on a held direction'
        }
        $null=Read-Frame releaseRight -VirtualKey 68
        $null=Read-Frame released -ElapsedNs 16666667
        $null=Read-Frame pageLeft -VirtualKey 65 -Press
        if ((Read-Frame firstPage -ElapsedNs 16666667) -ne $cards) { throw 'Previous page changed' }
        $null=Read-Frame releaseLeft -VirtualKey 65
        $null=Read-Frame chooseDown -VirtualKey 49 -Press
        $null=Read-Frame chooseUp -VirtualKey 49
        $null=Read-Frame choose -ElapsedNs 16666667 -Png
        $null=Read-Frame resume -ElapsedNs 16666667 -Png
    }
    $proc.StandardInput.Close()
    if (!$proc.WaitForExit(8000) -or $proc.ExitCode) { throw 'Native damage probe failed' }
} finally {
    try {
        if (!$proc.HasExited) { $proc.Kill(); $proc.WaitForExit() }
        $playerLog=$trace.GetAwaiter().GetResult()
        $playerLog | Set-Content -LiteralPath "$dir/renderer.txt"
    } finally { $proc.Dispose() }
}
Get-GameTrace 0
$metrics | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath "$dir/trace.json"
if ($TweenMatrix) {
    # Measure only colored glyphs, in coordinates relative to each cell. Labels
    # and absolute placement must not contribute to the motion signatures.
    $names='rise','punch','arc','bounce','wave','shake','burst'
    if ($BattleMatrix) { $names='attack','magic','critical','heal','shield','dot','multi' }
    $motion=@{}
    $samples=foreach ($tick in 0,4,8,16,24,48) {
        if ($states["tick-$tick"].tick -ne $tick) { throw "Wrong matrix tick: $tick" }
        $bmp=[Drawing.Bitmap]::new("$dir/tick-$tick.png")
        try {
            for ($k=0; $k -lt 7; $k++) {
                $cx=120+240*($k%4); $cy=183
                if ($k -ge 4) { $cx+=120; $cy=393 }
                $pixels=[Collections.Generic.List[int]]::new()
                for ($y=-80; $y -lt 40; $y++) {
                    for ($x=-100; $x -lt 100; $x++) {
                        $c=$bmp.GetPixel($cx+$x,$cy+$y)
                        $visible=if ($BattleMatrix) {
                            if ($k -eq 3) { $c.G -gt 105 -and $c.G -gt $c.R+45 }
                            elseif ($k -eq 2) { $c.R -gt 135 -and $c.R -gt $c.G+60 }
                            elseif ($k -eq 5) { $c.R -gt 55 -and $c.R -gt $c.G+12 }
                            elseif ($k -eq 6) { $c.R -gt 70 -and $c.G -gt $c.B+12 }
                            else { $c.R+$c.G+$c.B -gt 250 -and $c.R+$c.G+$c.B -lt 730 }
                        } else { $c.R -gt 145 -and $c.G -gt 115 -and $c.B -lt 130 }
                        if ($visible) {
                            $pixels.Add(($y+80)*200+$x+100)
                        }
                    }
                }
                $name=$names[$k]
                if (($tick -eq 48 -and $pixels.Count) -or ($tick -lt 48 -and $pixels.Count -lt 100)) {
                    throw "Unexpected $name glyph count at tick $tick : $($pixels.Count) pixels"
                }
                $bytes=[Text.Encoding]::ASCII.GetBytes(($pixels -join ','))
                $sig=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))
                if ($tick -lt 48) { $motion[$name]+=$sig }
                [ordered]@{name=$name;tick=$tick;pixels=$pixels.Count;mask=$sig}
            }
        } finally { $bmp.Dispose() }
    }
    $samples | ConvertTo-Json | Set-Content -LiteralPath "$dir/matrix.json"
    if (@($motion.Values | Sort-Object -Unique).Count -ne 7) { throw 'Repeated animation in matrix' }
    foreach ($name in $names) {
        if (@($samples | Where-Object { $_.name -eq $name -and $_.tick -lt 48 } |
            ForEach-Object { $_.mask } | Sort-Object -Unique).Count -lt 3) { throw "Stationary number: $name" }
    }
    "PASS: seven WGL damage trajectories and expiry: $dir"
    return
}
if ($Arcade -and ($states.secondPage.first -ne 10 -or $states.secondPage.second -ne 11 -or
    $states.secondPage.third -ne 12 -or $states.heldRight.tick -ne $states.cards.tick -or
    $states.cards.status -ne 1 -or $states.cards.first -ne 7 -or
    $states.cards.second -ne 8 -or $states.cards.third -ne 9 -or $states.choose.status -ne 0 -or
    $states.choose.buttons -ne 16 -or $states.resume.tick -ne $states.cards.tick+1)) {
    throw 'Arcade cards or selection replay failed'
}
if ($states['tick-224'].kills -ne 0 -or $states['tick-232'].kills -ne 1 -or
    $states['tick-240'].score -ne 10 -or $states['tick-272'].tick -ne 272) {
    throw 'First kill or simulation timing changed'
}
# This pinned replay first hits near the top HUD. Look for the gold glyph
# below the target, not the persistent gold score at the right of the screen.
$previousY=176
foreach ($tick in 232,240,248,272) {
    $bmp=[Drawing.Bitmap]::new("$dir/tick-$tick.png")
    try {
        $rows=foreach ($y in 100..175) {
            foreach ($x in 428..468) {
                $c=$bmp.GetPixel($x,$y)
                if ($c.R -gt 175 -and $c.G -gt 145 -and $c.B -lt 130) { $y }
            }
        }
        $gold=$rows | Measure-Object -Minimum -Maximum -Average
        if ($tick -eq 272) {
            if ($gold.Count) { throw 'Expected the first glyph to fade' }
        } else {
            if ($gold.Count -lt 80 -or $gold.Maximum-$gold.Minimum -lt 20 -or $gold.Average -ge $previousY) {
                throw "Missing, clipped or stationary damage glyph at tick $tick"
            }
            $previousY=$gold.Average
        }
    } finally { $bmp.Dispose() }
}
"PASS: first kill, GPU glyph movement and fade: $dir"
