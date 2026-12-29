#requires -Version 7.5
# A reviewed overlay on the immutable gameplay export. The bare demo remains pinned.
param([Parameter(Mandatory)][string]$Stage)
$ErrorActionPreference='Stop'
if ([IO.Path]::GetFileName($Stage) -cnotmatch '^\.be-create-[a-f0-9]{32}$') {throw 'Expected a new gameplay staging directory'}
$file="$Stage/src/Rules.wang"
$rules=[IO.File]::ReadAllText($file).Replace("`r`n","`n")
if ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($rules))) -cne '8F103EB8F2DB4FD38BEE2BBF0E24067516CEAD210526913260A74505ED4EE995') {
    throw 'Review the 2D hit feedback before changing the demo revision'
}
$rules=$rules.Replace('    cd: int64;', "    cd: int64;`n    flash: int64;`n    uid: int64;")
$rules=$rules.Replace('    enemies: List<Enemy>;', "    enemies: List<Enemy>;`n    flashes: List<Enemy>;")
$rules=$rules.Replace('        enemies: none,', "        enemies: none,`n        flashes: List.New(),")
$rules=$rules.Replace('enemies: es, bullets: bs, gems: gs, choices:', 'enemies: es, flashes: ghosts, bullets: bs, gems: gs, choices:')
$rules=$rules.Replace('hp_max: eh, cd: 0 }','hp_max: eh, cd: 0, flash: 0, uid: s.frames * 3 + n + 1 }')
$rules=$rules.Replace('fn CopyState(prev: GameState) -> GameState {',@'
fn CloneEnemy(e: Enemy, advance: bool) -> Enemy {
    var flash = e.flash;
    if (advance && flash > 0) { flash -= 1; }
    return new Enemy { x: e.x, y: e.y, kind: e.kind, hp: e.hp, hp_max: e.hp_max, cd: e.cd, uid: e.uid, flash: flash };
}

fn CopyState(prev: GameState, step: bool) -> GameState {
    const advance = step && prev.status == "play";
    const ghosts: List<Enemy> = List.New();
    var j: int32 = 0;
    while (j < prev.flashes.Len()) {
        const ghost = CloneEnemy(prev.flashes.Get(j), advance);
        if (ghost.flash > 0) { ghosts.Push(ghost); }
        j += 1;
    }
'@)
$rules=$rules.Replace('es.Push(new Enemy { x: e.x, y: e.y, kind: e.kind, hp: e.hp, hp_max: e.hp_max, cd: e.cd });','es.Push(CloneEnemy(e, advance));')
$rules=$rules.Replace("CopyState(prev);`n    if (s.status != `"play`"", "CopyState(prev, true);`n    if (s.status != `"play`"").Replace('CopyState(prev);','CopyState(prev, false);')
$damage = '        e.hp = e.hp - dmg;'
if ($rules.Split($damage,[StringSplitOptions]::None).Length -ne 2) { throw 'Expected one Demo2D damage site' }
$rules=$rules.Replace($damage,@'
        if (e.hp <= 0 || dmg <= 0) { return; }
        e.flash = 6;
        e.hp = e.hp - dmg;
        if (e.hp <= 0) {
            const ghost = CloneEnemy(e, false);
            if (self.flashes.Len() < 96) {
                self.flashes.Push(ghost);
            } else {
                // Keep the latest 96 in draw order, reusing the bounded list.
                var at: int32 = 1;
                while (at < self.flashes.Len()) {
                    const dst = self.flashes.Get(at - 1);
                    const src = self.flashes.Get(at);
                    dst.x = src.x; dst.y = src.y; dst.kind = src.kind;
                    dst.hp = src.hp; dst.hp_max = src.hp_max; dst.cd = src.cd;
                    dst.flash = src.flash; dst.uid = src.uid;
                    at += 1;
                }
                self.flashes.Set(at - 1, ghost);
            }
        }
'@)
[IO.File]::WriteAllText($file,$rules.Replace("`r`n","`n"))
