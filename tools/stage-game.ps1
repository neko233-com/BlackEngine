#requires -Version 7.5
# Only use in a fresh, isolated engine profile. No manifest or build hooks
# from the project are copied. As for any native build, use trusted code.
param([Parameter(Mandatory)][string]$Project,[Parameter(Mandatory)][string]$Stage,
      [string]$Entry,[ValidateRange(1,4)][int]$Speed=1,
      [switch]$GameplayOnly,[switch]$ModuleSourcesOnly,[string[]]$ModuleFiles)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/player-boundary.ps1"
function Copy-GameSource($src,$dst) {
    if ((Get-Item -Force -LiteralPath $src).Attributes -band [IO.FileAttributes]::ReparsePoint) {
        throw 'Refusing a linked game source'
    }
    [void][IO.Directory]::CreateDirectory($dst)
    foreach ($f in Get-ChildItem -Force -LiteralPath $src) {
        if ($f.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Refusing a linked game source' }
        if ($f.PSIsContainer) { Copy-GameSource $f.FullName "$dst/$($f.Name)" }
        elseif ($f.Extension -ceq '.wang') {
            if ($ModuleFiles -and [IO.Path]::GetRelativePath($Project,$f.FullName).Replace('\','/') -cnotin $ModuleFiles) { continue }
            Assert-BePlayerInput $f.FullName
            [IO.File]::Copy($f.FullName,"$dst/$($f.Name)")
        }
    }
}
$dir = (Get-Item -LiteralPath "$Stage/src").FullName
$projectInfo = Get-Content -LiteralPath "$Project/blackengine.project.json" -Raw | ConvertFrom-Json
$gameplayRel = [string]$projectInfo.gameplay
if ($gameplayRel -cnotin @('src/gameplay.wang','src/GamePlay.wang')) { throw "Invalid gameplay entry: $gameplayRel" }
$gameplayFile = Split-Path -Leaf $gameplayRel
if (!$ModuleSourcesOnly) {
    $unit = Get-Item -LiteralPath $Entry
    if ($unit.DirectoryName -ne $dir -or $unit.Name -cnotin 'PlayerGeometry.wang','WindowsPlayer.wang' -or $unit.LinkType) { throw 'Invalid staged player entry' }
}
if ([IO.Path]::Exists("$dir/project")) { throw 'Project already staged' }
Copy-GameSource "$Project/src" "$dir/project"
if (![IO.File]::Exists("$dir/project/$gameplayFile")) { throw "Project requires $gameplayRel" }
if ([IO.Path]::Exists("$Project/src/damage_binding.wang") -or [IO.Path]::Exists("$Project/assets/damage.prefab")) {
    # Regenerate in the isolated copy only, including gameplay-only stages.
    $binding=& "$PSScriptRoot/stage-damage-prefab.ps1" -Project $Project -SourceDirectory "$dir/project" -RequireBinding
    [IO.File]::WriteAllText("$dir/project/damage_binding.wang",$binding)
}
& "$PSScriptRoot/stage-framework.ps1" -Project $Project -Stage $Stage
if ($ModuleSourcesOnly) { return }
$source = [IO.File]::ReadAllText($unit.FullName)
# Keep project imports ahead of optional renderer modules: gameplay-only
# reload DLLs and simulation benchmarks have no renderer dependency.
$imports = 'import "project/' + $gameplayFile + '" as gameplay;' + [char]10
$source += @"

pub fn project_create() -> gameplay.Session {
    return gameplay.start($Speed);
}
pub fn project_speed(session: gameplay.Session, value: int64) -> int64 {
    if (value == 0) { session.speed = $Speed; }
    else { session.speed = value; }
    return session.speed;
}
pub fn project_frame(session: gameplay.Session, ticks: int64, keys: int64) -> List<float64> {
    return gameplay.frame(session, ticks, keys);
}
"@
if ($projectInfo.template -ceq 'demo2d') {
    $source += @'

pub fn project_sprites(session: gameplay.Session, width: int64, height: int64) -> List<float64> {
    return gameplay.sprites(session, width, height);
}
'@
}
if ($unit.Name -ceq 'WindowsPlayer.wang' -and [IO.File]::Exists("$dir/project/Duo.wang")) {
    $imports = 'import "project/Duo.wang" as duo;' + [char]10 + $imports
    $source += @'

pub fn project_duo(session: gameplay.Session, tick: int64, p1: int64, p2: int64) -> List<float64> {
    return duo.frame(session, tick, p1, p2);
}
'@
}
if (!$GameplayOnly) {
    $fx=& "$PSScriptRoot/read-particle-settings.ps1" -Project $Project -Sprites:($projectInfo.template -ceq 'demo2d')
    if ($fx -and $fx.enabled) {
        & "$PSScriptRoot/stage-vfx.ps1" -Stage $Stage
        $canvas=if ($fx.canvas) { 'true' } else { 'false' }
        $imports += 'import "particles/PlayerEmitter.wang" as emitter;' + [char]10
        $source += @"

pub fn project_vfx_defaults() -> List<int64> {
    return [1, $([int]$fx.canvas), $($fx.seed), $($fx['count']), $($fx.life), $($fx.interval),
            $($fx.x), $($fx.y), $($fx.z), $($fx.rgb)];
}
pub fn project_vfx_create(canvas: int64, seed: int64, count: int64, life: int64, interval: int64,
                          x: int64, y: int64, z: int64, rgb: int64) -> emitter.Emitter {
    return emitter.Create(seed, canvas == 1, interval, count, life, x, y, z, rgb);
}
pub fn project_vfx_advance(e: emitter.Emitter, ticks: int64, speed: int64) -> int64 {
    if (speed == 0) { return emitter.Advance(e, ticks * $Speed); }
    return emitter.Advance(e, ticks * speed);
}
pub fn project_vfx_draw(e: emitter.Emitter) -> List<float64> { return emitter.Draw(e); }
pub fn project_vfx_hash(e: emitter.Emitter) -> int64 { return emitter.Hash(e); }
pub fn project_vfx_canvas() -> int64 {
    if ($canvas) { return 1; }
    return 0;
}
"@
    }
}
[IO.File]::WriteAllText($unit.FullName,$imports + $source)
