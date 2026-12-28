#requires -Version 7.5
# Only use in a fresh, isolated engine profile. No manifest or build hooks
# from the project are copied. As for any native build, use trusted code.
param([Parameter(Mandatory)][string]$Project,[Parameter(Mandatory)][string]$Stage,
      [string]$Entry,[ValidateRange(1,4)][int]$Speed=1,
      [switch]$GameplayOnly,[switch]$ModuleSourcesOnly,[switch]$WindowsEmbedHost,[switch]$LinuxEmbedHost,
      [switch]$MacMetalEmbedHost,[switch]$DeferLive2D,[string[]]$ModuleFiles,
      [switch]$Development,[string]$Compiler,[hashtable]$SceneHooks)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/player-boundary.ps1"
$dir = (Get-Item -LiteralPath "$Stage/src").FullName
$projectInfo = Get-Content -LiteralPath "$Project/blackengine.project.json" -Raw | ConvertFrom-Json
$gameplayRel = [string]$projectInfo.gameplay
if ($gameplayRel -cnotin @('src/gameplay.wang','src/GamePlay.wang')) { throw "Invalid gameplay entry: $gameplayRel" }
$gameplayFile = Split-Path -Leaf $gameplayRel
if ($WindowsEmbedHost -and ($GameplayOnly -or $ModuleSourcesOnly)) { throw 'WindowsEmbedHost requires a staged WindowsPlayer entry' }
if ($LinuxEmbedHost -and ($WindowsEmbedHost -or $MacMetalEmbedHost -or $GameplayOnly -or $ModuleSourcesOnly)) { throw 'LinuxEmbedHost requires a staged Linux game entry' }
if ($MacMetalEmbedHost -and ($WindowsEmbedHost -or $GameplayOnly -or $ModuleSourcesOnly)) { throw 'MacMetalEmbedHost requires a staged MacMetalPlayer entry' }
if (!$ModuleSourcesOnly) {
    $unit = Get-Item -LiteralPath $Entry
    if ($unit.DirectoryName -ne $dir -or $unit.Name -cnotin 'PlayerGeometry.wang','WindowsPlayer.wang','MacMetalPlayer.wang' -or $unit.LinkType) { throw 'Invalid staged player entry' }
    if ($WindowsEmbedHost -and $unit.Name -cne 'WindowsPlayer.wang') { throw 'WindowsEmbedHost requires WindowsPlayer.wang' }
    if ($LinuxEmbedHost -and $unit.Name -cne 'PlayerGeometry.wang') { throw 'LinuxEmbedHost requires PlayerGeometry.wang' }
    if ($MacMetalEmbedHost -and $unit.Name -cne 'MacMetalPlayer.wang') { throw 'MacMetalEmbedHost requires MacMetalPlayer.wang' }
}
if ([IO.Path]::Exists("$dir/project")) { throw 'Project already staged' }
Copy-BePlayerSources "$Project/src" "$dir/project" $ModuleFiles
& "$PSScriptRoot/stage-visuals.ps1" -Stage $Stage -Development:$Development -Compiler $Compiler -SceneHooks $SceneHooks
if([IO.File]::Exists("$dir/project/BuildVariant.wang") -and ![IO.Path]::Exists("$Project/src/BuildVariant.wang")){
    $values=@{}
    if([IO.File]::Exists("$Project/build.variant.json")){
        $marker=Get-Item -LiteralPath "$Project/build.variant.json" -Force
        if($marker.LinkType -or $marker.Length -gt 8192){throw 'Invalid build variant marker'}
        $values=[IO.File]::ReadAllText($marker.FullName)|ConvertFrom-Json -AsHashtable -DateKind String
    }
    if([IO.File]::Exists("$Project/player.settings.json")){
        $values.applicationId=(& "$PSScriptRoot/player-identity.ps1" -Project $Project).applicationId
    }
    $module="$dir/project/BuildVariant.wang"
    $text=[IO.File]::ReadAllText($module)
    foreach($field in 'Id','ApplicationId','AppId','Brand','Environment','Channel','Review','Market','Endpoint'){
        $key=$field.Substring(0,1).ToLowerInvariant()+$field.Substring(1)
        if(!$values[$key]){continue}
        if($values[$key] -isnot [string] -or $values[$key] -cnotmatch '\A[A-Za-z0-9./:~_-]{1,255}\z'){throw "Invalid public build value: $key"}
        $text=$text -creplace ("(pub fn $field\(\)->string\{return )`"[^\x22]*`""),('${1}"'+$values[$key]+'"')
    }
    [IO.File]::WriteAllText($module,$text)
}
if (![IO.File]::Exists("$dir/project/$gameplayFile")) { throw "Project requires $gameplayRel" }
if ([IO.Path]::Exists("$Project/src/damage_binding.wang") -or [IO.Path]::Exists("$Project/assets/damage.prefab")) {
    # Regenerate in the isolated copy only, including gameplay-only stages.
    $binding=& "$PSScriptRoot/stage-damage-prefab.ps1" -Project $Project -SourceDirectory "$dir/project" -RequireBinding
    [IO.File]::WriteAllText("$dir/project/damage_binding.wang",$binding)
}
& "$PSScriptRoot/stage-framework.ps1" -Project $Project -Stage $Stage
if(!$DeferLive2D -and [IO.File]::Exists("$Project/vendor/BlackEngine-Live2D/be-live2d.json")){
    & "$PSScriptRoot/live2d-package.ps1" -Project $Project -Action stage -Stage $Stage
}
if ($ModuleSourcesOnly) { return }
$source = [IO.File]::ReadAllText($unit.FullName)
$geometryLength=$source.Length
# Only the staged copy can select the frame contract. Older projects with
# list-returning callbacks keep their existing adapter and source bytes.
$callbacks=[IO.File]::ReadAllText("$dir/project/$gameplayFile")
$versioned=$callbacks -cmatch '(?m)^[ \t]*pub\s+fn\s+FrameApiVersion\b'
if ($versioned -and $callbacks -cnotmatch '(?m)^[ \t]*pub\s+fn\s+FrameApiVersion\s*\(\s*\)\s*->\s*int64\s*\{\s*return\s+2\s*;\s*\}') {
    throw 'Unsupported FrameApiVersion. Expected a literal version 2.'
}
$idleDeclared=$callbacks -cmatch '(?m)^[ \t]*pub\s+fn\s+IdleCacheSafe\b'
$idleSafe=$callbacks -cmatch '(?m)^[ \t]*pub\s+fn\s+IdleCacheSafe\s*\(\s*session\s*:\s*Session\s*\)\s*->\s*bool\b'
if ($idleDeclared -and !$idleSafe) {
    throw 'Unsupported IdleCacheSafe. Expected pub fn IdleCacheSafe(session: Session) -> bool.'
}
# Keep project imports ahead of optional renderer modules: gameplay-only
# reload DLLs and simulation benchmarks have no renderer dependency.
$imports = 'import "project/' + $gameplayFile + '" as gameplay;' + [char]10
$source += @"

pub fn project_create() -> gameplay.Session {
    return gameplay.start($Speed);
}
"@
if ($WindowsEmbedHost -or $LinuxEmbedHost) {
    $source += @"

pub fn project_speed(value: int64) -> int64 {
    if (value < 0 || value > 4) { return -1; }
    if (value == 0) { return $Speed; }
    return value;
}
"@
} else {
    $source += @"

pub fn project_speed(session: gameplay.Session, value: int64) -> int64 {
    if (value == 0) { session.speed = $Speed; }
    else { session.speed = value; }
    return session.speed;
}
"@
}
if ($versioned) {
    $buffer=if ($projectInfo.template -ceq 'demo2d') { 'info' } else { 'poses' }
    $source += @"

pub fn project_frame_api() -> int64 { return gameplay.FrameApiVersion(); }
pub fn project_frame(session: gameplay.Session, ticks: int64, keys: int64) {
    gameplay.frame(session, ticks, keys);
}
pub fn project_frame_value(session: gameplay.Session, index: int32) -> float64 {
    return session.$buffer.Get(index);
}
"@
    if ($idleSafe) {
        $source += @'

pub fn project_idle_cache_safe(session: gameplay.Session) -> bool {
    return gameplay.IdleCacheSafe(session);
}
'@
    }
} else {
    $source += @'

pub fn project_frame(session: gameplay.Session, ticks: int64, keys: int64) -> List<float64> {
    return gameplay.frame(session, ticks, keys);
}
'@
}
if ($projectInfo.template -ceq 'demo2d' -and $versioned) {
    $source += @'

pub fn project_sprites(session: gameplay.Session, width: int64, height: int64) -> int32 {
    gameplay.sprites(session, width, height);
    return session.batch.Len();
}
pub fn project_sprite_value(session: gameplay.Session, index: int32) -> float64 {
    return session.batch.Get(index);
}
'@
} elseif ($projectInfo.template -ceq 'demo2d') {
    $source += @'

pub fn project_sprites(session: gameplay.Session, width: int64, height: int64) -> List<float64> {
    return gameplay.sprites(session, width, height);
}
'@
}
if ($unit.Name -ceq 'PlayerGeometry.wang') {
    # Browser hosts render the cooked mesh independently. Only the session
    # wrappers belong in the input tape interpreter's per-frame program.
    $webSession=$imports+'@Version("1")'+[char]10+$source.Substring($geometryLength)
    if ($callbacks -cmatch '(?m)^pub fn PlayerLogs\(mask: int64\) -> string') {
        $webSession+=[char]10+'pub fn project_logs(mask:int64)->string { return gameplay.PlayerLogs(mask); }'+[char]10
    }
    [IO.File]::WriteAllText("$dir/WebSession.wang",$webSession)
}
if ($unit.Name -ceq 'WindowsPlayer.wang' -and [IO.File]::Exists("$dir/project/Duo.wang")) {
    $imports = 'import "project/Duo.wang" as duo;' + [char]10 + $imports
    if ($versioned) {
        $source += @'

pub fn project_duo(session: gameplay.Session, tick: int64, p1: int64, p2: int64) {
    duo.frame(session, tick, p1, p2);
}
'@
    } else {
    $source += @'

pub fn project_duo(session: gameplay.Session, tick: int64, p1: int64, p2: int64) -> List<float64> {
    return duo.frame(session, tick, p1, p2);
}
'@
    }
}
if (!$GameplayOnly) {
    $fx=& "$PSScriptRoot/read-particle-settings.ps1" -Project $Project -Sprites:($projectInfo.template -ceq 'demo2d')
    if ($fx -and $fx.enabled) {
        & "$PSScriptRoot/stage-vfx.ps1" -Stage $Stage
        $canvas=if ($fx.canvas) { 'true' } else { 'false' }
        $imports += 'import "particles/PlayerEmitter.wang" as emitter;' + [char]10
        $vfxWrappers=@"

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
        $source += $vfxWrappers
        # The WBC player needs only the validated VFX bridge, not the renderer
        # and scene AOT translation unit that also consumes these wrappers.
        $wbcVfxPath=Join-Path $dir 'BePlayerVfx.wang'
        if ([IO.Path]::Exists($wbcVfxPath)) { throw 'Native WBC particle adapter already exists in the private stage' }
        $wbcVfx='import "particles/PlayerEmitter.wang" as emitter;'+[Environment]::NewLine+
            '@Version("1")'+[Environment]::NewLine+$vfxWrappers
        [IO.File]::WriteAllText($wbcVfxPath,$wbcVfx,[Text.UTF8Encoding]::new($false))
    }
}
[IO.File]::WriteAllText($unit.FullName,$imports + $source)
