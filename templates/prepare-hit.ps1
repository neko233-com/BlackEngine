#requires -Version 7.5
# A reviewed overlay on the immutable gameplay export. The bare demo remains pinned.
param([Parameter(Mandatory)][string]$Stage)
$ErrorActionPreference='Stop'
if ([IO.Path]::GetFileName($Stage) -cnotmatch '^\.be-create-[a-f0-9]{32}$') {throw 'Expected a new gameplay staging directory'}
$file="$Stage/src/main.wang"
$rules=[IO.File]::ReadAllText($file).Replace("`r`n","`n")
if ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($rules))) -cne 'A68B86CA8CAFF86632927D9624B3CC9E299C451404AB40A68C999405E55775F7') {
    throw 'Review the 2D hit feedback before changing the demo revision'
}
$rules=$rules.Replace('    cd: int64;', "    cd: int64;`n    flash: int64;`n    uid: int64;")
$rules=$rules.Replace('    enemies: List<Enemy>;', "    enemies: List<Enemy>;`n    flashes: List<Enemy>;")
$rules=$rules.Replace('        enemies: none,', "        enemies: none,`n        flashes: List.New(),")
$rules=$rules.Replace('enemies: es, bullets: bs, gems: gs, choices:', 'enemies: es, flashes: ghosts, bullets: bs, gems: gs, choices:')
$rules=$rules.Replace('hp_max: eh, cd: 0 }','hp_max: eh, cd: 0, flash: 0, uid: s.frames * 3 + n + 1 }')
$rules=$rules.Replace('fn copy_state(prev: GameState) -> GameState {',@'
fn CloneEnemy(e: Enemy, advance: bool) -> Enemy {
    var flash = e.flash;
    if (advance && flash > 0) { flash -= 1; }
    return new Enemy { x: e.x, y: e.y, kind: e.kind, hp: e.hp, hp_max: e.hp_max, cd: e.cd, uid: e.uid, flash: flash };
}

fn CopyState(prev: GameState, step: bool) -> GameState {
    let advance = step && prev.status == "play";
    let ghosts: List<Enemy> = List.New();
    var j: int32 = 0;
    while (j < prev.flashes.Len()) {
        let ghost = CloneEnemy(prev.flashes.Get(j), advance);
        if (ghost.flash > 0) { ghosts.Push(ghost); }
        j += 1;
    }
'@)
$rules=$rules.Replace("CopyState(prev);`n    if (s.status != `"play`"", "CopyState(prev, true);`n    if (s.status != `"play`"").Replace('CopyState(prev);','CopyState(prev, false);')
$rules=$rules.Replace("copy_state(prev);`n    if s.status != `"play`"", "copy_state(prev, true);`n    if s.status != `"play`"").Replace('copy_state(prev);','copy_state(prev, false);')
$rules=$rules.Replace('    let e = s.enemies.Get(ei as int32);\n    e.hp = e.hp - dmg;',@'
    if (e.hp <= 0 || dmg <= 0) { return; }
    e.flash = 6;
    e.hp = e.hp - dmg;
    if (e.hp <= 0) {
        if (s.flashes.Len() >= 96) { s.flashes.Remove(0 as int32); }
        s.flashes.Push(e);
    }
'@)
[IO.File]::WriteAllText($file,$rules.Replace("`r`n","`n"))
