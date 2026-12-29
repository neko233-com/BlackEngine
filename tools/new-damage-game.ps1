#requires -Version 7.5
# Project code only. Never patch a demo, an installed player or a user's project.
param([Parameter(Mandatory)][string]$Project,[string]$ApplicationId,[switch]$Arcade)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$Project=[IO.Path]::TrimEndingDirectorySeparator($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Project))
if ([IO.Path]::Exists($Project)) { throw 'Choose a new project directory' }
$parent=[IO.Path]::GetDirectoryName($Project)
if (![IO.Directory]::Exists($parent)) { throw 'Choose an existing project parent folder' }
$ancestor=[IO.DirectoryInfo]::new($parent)
while ($ancestor) {
    if ($ancestor.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Project parent links are not allowed' }
    $ancestor=$ancestor.Parent
}
function ReviewedText([string]$file,[string]$sha256) {
    $item=Get-Item -LiteralPath $file -Force
    if ($item.PSIsContainer -or $item.Length -gt 1MB) { throw "Expected a small source file: $file" }
    for ($p=$item.FullName; $p; $p=[IO.Path]::GetDirectoryName($p)) {
        if ([IO.File]::GetAttributes($p) -band [IO.FileAttributes]::ReparsePoint) {
            throw "Source link not allowed: $p"
        }
    }
    $body=[IO.File]::ReadAllText($file).Replace("`r`n","`n")
    if ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($body))) -cne $sha256) {
        throw "Review the damage hooks before changing $file"
    }
    $body
}
$opts=@{}
if ($PSBoundParameters.ContainsKey('ApplicationId')) { $opts.ApplicationId=$ApplicationId }
$templates="$PSScriptRoot/../templates"
$demo="$templates/sources/arcade"
if ($Arcade -and ![IO.File]::Exists("$demo/src/arsenal.wang")) {
    throw 'Arcade requires the reviewed templates/sources/arcade overlay, which is unavailable in this checkout.'
}
$stage=Join-Path $parent ('.be-damage-'+[guid]::NewGuid().ToString('N'))
$tmp=New-Item -ItemType Directory -Path $stage
try {
    $work=Join-Path $stage ([IO.Path]::GetFileName($Project))
    $info=& "$PSScriptRoot/templates.ps1" -Action Create -Id demo2d -ScenePreset gameplay -Project $work @opts
    if (($info | ConvertFrom-Json).revision -cne 'f60e3906d08d3048f8e6c15f2a6c6b5b81b81edd') {
        throw 'Review the pinned Demo2D revision before exporting damage text'
    }
    $src="$work/src"
    $null=ReviewedText "$src/main.wang" '9B6E2C87AE653B1F5CF43953DD68FB5341F7ECBE2F6C875199A325FBDED11D7B'
    $rulesPath="$src/Rules.wang"
    $rules=ReviewedText $rulesPath '84C37976CDA3BEBCBFE321D4FE88076EBE76B852803AAE3E8057D038AB1B4F4B'
    $adapter=ReviewedText "$src/gameplay.wang" '100C35A70ED4C5ACE4B41F8B79F90903517F6414B8F27134575C2A9DA7356A57'
    if ($Arcade) {
        # The optional overlay has independent hashes and never changes the pinned base.
        $rulesPath="$src/main.wang"
        $adapter=$adapter.Replace('import "Rules.wang" as game;','import "main.wang" as game;')
        $rules=ReviewedText "$demo/src/main.wang" 'B887BE73FB8930988D2DC9679F64F5815B68C7AADE007258B6FD946005ECE7CD'
        $anime=ReviewedText "$demo/src/Anime.wang" '7104E03222471A83AF02EA6B8B3E90B95568CBBF5C569687F8455D1CCB4AB412'
        [IO.File]::WriteAllText("$src/Anime.wang",$anime)
        $arsenal=ReviewedText "$demo/src/arsenal.wang" '2B9FE49592099A301994E54A3D97277E2FF6964647BB88F4A563045AD36B5C76'
        $tests=ReviewedText "$demo/tests/arsenal.test.wang" '131529A0F120964181FB48D99F203DF23ABB9DE1E2CE7CB2EDC018C77703424B'
        $guide=ReviewedText "$demo/docs/arsenal.md" '1EE557EE59906091E8CBCAEF294358FC239AD880CB38EE8EE387732353644BD8'
        [IO.File]::WriteAllText("$src/arsenal.wang",$arsenal)
        [IO.File]::WriteAllText("$work/tests/arsenal.test.wang",$tests)
        [IO.File]::WriteAllText("$work/ARCADE.md",$guide)
        [IO.File]::Copy("$templates/damage-arcade.test.wang.in","$work/tests/arcade.test.wang")
        [IO.File]::AppendAllText("$work/AGENTS.md","`n- ARCADE.md: local reviewed gameplay overlay, not the pinned rules. Start fresh snapshots for this variant.`n")
        $adapter='import "arsenal.wang" as arsenal;'+[char]10+$adapter
        $adapter=$adapter.Replace('    world(p);',"    world(p);`n    drawCharm(p);")
        $adapter=$adapter.Replace('    if (s.status == "play") { return; }',"    charmStatus(p);`n    if (s.status == `"play`") { return; }")
        # Each added source, test and guide is reviewed independently, never glob a project.
        $files=[ordered]@{
            'docs/embers.md'='37C87CFDD028A2625CF4BCFB389B96AF88751C7A103F9E8328E7BFB9CD751F37'
            'docs/runes.md'='4867E3610A2537C493597F278C41ABFCA8F2FB16A66F16363586C1B62C181FC4'
            'docs/spirits.md'='1AC2DC4CFE20C9DB414EF25B497F88E95BBB84E45CE9C1A452A9CBBEFE44BE79'
            'src/embers.wang'='0BA7643FC610F81AA285EF3504FA6DC062A3AA6E6AE837A6CC444D3073174786'
            'src/runes.wang'='89FA9ACBB396FF969C1456FBCFF3198471ACCB086A9178B9C4475D8DBF70B8EC'
            'src/spell.wang'='AF093C5853FDA4A0354C1D75555E193FB9466BD53E66C381A98436C4FD41848E'
            'src/spirits.wang'='20506F7938B9FDAE97642BAF1776F76819FA0A6A1E94B44696C89E83AE850ACC'
            'tests/embers.test.wang'='DCE15C7D1A580F56FB02576E6E66804EA5D91273D80C2C5B9DCFBB4BEAD20F9A'
            'tests/fifty.test.wang'='4BDF3269CCBB59A9C0BFD39FC52907B5479E1A4F4D11BB833EFE071B9C3C2B7A'
            'tests/runes.test.wang'='018BEF75959E7F9907025DE2B2C29A24EBEFEFE3E8CF7A0A869F490EE96900DA'
            'tests/spirits.test.wang'='FAD27328EB611AE5566847491C3AF12391158ACA1F66DF84B67901726A588930'
        }
        foreach ($path in $files.Keys) {
            $text=ReviewedText "$demo/$path" $files[$path]
            $dest=if ($path.StartsWith('docs/')) { [IO.Path]::GetFileName($path) } else { $path }
            [IO.File]::WriteAllText("$work/$dest",$text)
        }
        $adapter=$adapter.Replace('    state: game.GameState;', "    pageKeys: int64;`n    state: game.GameState;")
        $adapter=$adapter.Replace('speed: speed, info:', 'pageKeys: 0, speed: speed, info:')
        $adapter=$adapter.Replace('        if (keys >= 128) {',@'
        const previous = p.pageKeys;
        p.pageKeys = keys % 4;
        if (keys >= 128) {
'@)
        $adapter=$adapter.Replace('            var choice: int32 = -1;',@'
            if (keys < 16 && p.pageKeys != previous) {
                if (p.pageKeys == 1) { p.state = game.PageUpgrade(p.state, -1); }
                if (p.pageKeys == 2) { p.state = game.PageUpgrade(p.state, 1); }
            }
            var choice: int32 = -1;
'@)
        $adapter=$adapter.Replace('    hud(p);','    if (p.state.status == "upgrade") { deck(p); return; }'+[char]10+'    hud(p);')
        $adapter+="`n"+[IO.File]::ReadAllText("$templates/damage-arcade.wang.in")
    } else {
        # Record the position before the simulation removes the defeated enemy.
        # Preserve constants, input, random state and scoring.
        # The next simulation snapshot owns its events. The adapter reads
        # this tick's triples without passing a borrowed list into Step.
        $rules=$rules.Replace('    flashes: List<Enemy>;', "    hitPoints: List<float64>;`n    flashes: List<Enemy>;")
        $rules=$rules.Replace('        enemies: none,',"        hitPoints: List.New(),`n        enemies: none,")
        $rules=$rules.Replace('        enemies: es, flashes:',"        hitPoints: List.New(),`n        enemies: es, flashes:")
        $rules=$rules.Replace('        e.flash = 6;',@'
        self.hitIds.Push(e.uid);
        self.hitPoints.Push(e.x);
        self.hitPoints.Push(e.y);
        self.hitPoints.Push(dmg as float64);
        e.flash = 6;
'@)
    }
    # The parallel ID stream preserves the public position / amount triples.
    $rules=$rules.Replace('    flashes: List<Enemy>;', "    hitIds: List<int64>;`n    flashes: List<Enemy>;")
    $rules=$rules.Replace('        enemies: none,',"        hitIds: List.New(),`n        enemies: none,")
    $rules=$rules.Replace('        enemies: es, flashes:',"        hitIds: List.New(),`n        enemies: es, flashes:")
    if ($Arcade) { $rules=$rules.Replace('hits.Push(e.x);','s.hitIds.Push(e.uid); hits.Push(e.x);') }
    [IO.File]::WriteAllText($rulesPath,$rules)
    # The GPU adapter owns a separate binding and reusable event buffer per session.
    $adapter=$adapter.Replace('@Version("1")',('import "damage_binding.wang" as damage;'+[char]10+'import "BattleNumberHelper.wang" as numbers;'+[char]10+'@Version("1")'))
    $adapter=$adapter.Replace('    state: game.GameState;',@'
    state: game.GameState;
    damageText: damage.Binding;
    hits: List<float64>;

    pub fn DrawNumbers(source: damage.Binding, ox: float64, oy: float64) {
        const pool = source.pool;
        var i: int64 = 0;
        while (i < pool.count) {
            const count = damage.Measure(source, i, self.batch.Len(), ox, oy, self.w, self.h);
            var j: int32 = 0;
            while (j < count) {
                const glyph = pool.poses.Get(j);
                self.Emit(pool.glyphTiles.Get(j), glyph.x, glyph.y, glyph.scale, glyph.scale,
                    pool.glyphColor, glyph.alpha, pool.glyphAngle);
                j += 1;
            }
            i += 1;
        }
    }
'@)
    # Render presets insert their own fields before state. Keep the entire
    # preset initializer when attaching the damage component and event buffer.
    $adapter=$adapter.Replace('    return new Session {',@'
    const hits: List<float64> = List.New();
    return new Session { damageText: damage.create(), hits: hits,
'@)
    $adapter=$adapter.Replace('            p.state = game.NewState();',@'
            p.state = game.NewState();
            p.hits.Clear();
            p.damageText = damage.create();
'@)
    $adapter=$adapter.Replace('                p.state = game.Step(p.state, input, 1.0 / 60.0);',@'
                damage.tick(p.damageText);
                const hits = p.hits;
                const hp = p.state.hp;
                p.state = game.StepWithHits(p.state, input, 1.0 / 60.0, hits);
                var hitIndex: int32 = 0;
                while (hitIndex < hits.Len()) {
                    const uid = p.state.hitIds.Get((hitIndex / 3) as int32);
                    numbers.CreateBattleNum(p.damageText, hits.Get(hitIndex), hits.Get(hitIndex + 1), 10, hits.Get(hitIndex + 2) as int64, 0, uid, false);
                    hitIndex += 3;
                }
                if (p.state.hp > hp) {
                    numbers.Heal(p.damageText, p.state.x, p.state.y, p.state.hp - hp);
                }
'@)
    $adapter=$adapter.Replace('    hud(p);',@'
    p.DrawNumbers(p.damageText, camera(p.state.x, 240.0, p.w), camera(p.state.y, 144.0, p.h));
        hud(p);
'@)
    if (!$Arcade) {
        $adapter=$adapter.Replace('p.state = game.StepWithHits(p.state, input, 1.0 / 60.0, hits);',@'
p.state = game.Step(p.state, input, 1.0 / 60.0);
                hits.Clear();
                var point: int32 = 0;
                while (point < p.state.hitPoints.Len()) {
                    hits.Push(p.state.hitPoints.Get(point));
                    point += 1;
                }
'@)
    }
    [IO.File]::WriteAllText("$src/gameplay.wang",$adapter)
    [IO.File]::Copy("$templates/battle-number.wang.in","$src/BattleNumberHelper.wang")
    $test=[IO.File]::ReadAllText("$templates/battle-number.test.wang.in")
    if (!$Arcade) { $test=$test.Replace('import "../src/main.wang" as game;','import "../src/Rules.wang" as game;') }
    [IO.File]::WriteAllText("$work/tests/battle_number.test.wang",$test)
    [IO.File]::Copy("$templates/damage-component.wang.in","$src/BMFontComp233.wang")
    [IO.File]::Copy("$PSScriptRoot/../packages/damage-motion/src/Lib.wang","$src/damage_motion.wang")
    $test=[IO.File]::ReadAllText("$templates/damage-component.test.wang.in")
    if (!$Arcade) { $test=$test.Replace('import "../src/main.wang" as game;','import "../src/Rules.wang" as game;') }
    [IO.File]::WriteAllText("$work/tests/damage.test.wang",$test)
    [IO.File]::WriteAllText("$work/assets/damage.prefab",'{"format":"blackengine.damage-prefab/1","node":1,"script":"BMFontComp233","enabled":true,"digits":[32,33,34,35,36,37,38,39,40,41],"color":"FFD45C","duration":45,"size":5,"tween":"punch","power":100}')
    $binding=& "$PSScriptRoot/stage-damage-prefab.ps1" -Project $work -SourceDirectory $src
    [IO.File]::WriteAllText("$src/damage_binding.wang",$binding)
    [IO.File]::Copy("$PSScriptRoot/../docs/damage-game.md","$work/DAMAGE.md")
    [IO.File]::AppendAllText("$work/AGENTS.md","`n- See DAMAGE.md. Keep assets/damage.prefab, src/BMFontComp233.wang, src/damage_motion.wang and the tick hooks in src/gameplay.wang together. Player staging regenerates damage_binding.wang only in its isolated source copy.`n")
    # Report source diagnostics before discarding the unpublished project.
    # Keep successful CLI output limited to the original project JSON.
    $diagnostics=[Collections.Generic.List[string]]::new()
    try {
        & "$PSScriptRoot/templates.ps1" -Action Check -Project $work | ForEach-Object {
            if ($diagnostics.Count -lt 8 -and $_ -match '^error:|^\s*--> ') {
                $diagnostics.Add(([string]$_).Replace($work,'<project>'))
            }
        }
    } catch {
        if (!$diagnostics.Count) { throw }
        throw "Damage template check failed before project creation.`n$($diagnostics -join [char]10)"
    }
    [IO.Directory]::Move($work,$Project)
    $info
} finally {
    $actual=Get-Item -LiteralPath $stage -Force
    if ($actual.FullName -ceq $tmp.FullName -and $actual.Parent.FullName -eq $parent -and
        $actual.Name -cmatch '^\.be-damage-[a-f0-9]{32}$' -and !$actual.LinkType) {
        Remove-Item -LiteralPath $actual.FullName -Recurse -Force
    }
}
