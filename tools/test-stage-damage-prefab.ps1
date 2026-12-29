#requires -Version 7.5
# Validate staging, not pixel output. Runs only on an isolated, disposable tree.
param()
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/../scripts/guard.ps1"
$base=New-BeRunCache
$root=$base.FullName
$project="$root/试验 Project"
$assets="$project/assets"
$src="$project/src"
$prefab="$assets/damage.prefab"
$binding="$src/damage_binding.wang"
$meta="$project/blackengine.project.json"
$scene="$assets/main.scene"
$helper="$PSScriptRoot/stage-damage-prefab.ps1"
$scan="$PSScriptRoot/reload-schema.ps1"
$json='{"format":"blackengine.damage-prefab/1","node":1,"script":"BMFontComp233","enabled":true,"digits":[32,33,34,35,36,37,38,39,40,41],"color":"FFD45C","duration":45,"size":5}'
$manifest='{"format":"blackengine.project/1","template":"demo2d","scene":"assets/main.scene","gameplay":"src/gameplay.wang"}'
$world=@'
{"format":"be.scene/1","camera":{"eye":[1,0,0],"target":[0,0,0],"fov":41},
 "sun":{"direction":[0,1,0],"intensity":1,"ambient":0.5},
 "nodes":[{"id":0,"name":"HUD","mesh":"empty","position":[0,0,0],"scale":[1,1,1],"active":true},
          {"id":1,"name":"Text","parent":0,"mesh":"empty","position":[0,0,0],"scale":[1,1,1]}]}
'@
$bad=0
function Write-Text([string]$File,[string]$Value) { [IO.File]::WriteAllText($File,$Value) }
function Generate { & $helper -Project $project -SourceDirectory $src -RequireBinding }
function Stage([switch]$Only,[switch]$Geometry) {
    $stage="$root/$([guid]::NewGuid().ToString('N'))"
    $null=[IO.Directory]::CreateDirectory("$stage/src")
    $entry=$Geometry ? "$stage/src/PlayerGeometry.wang" : "$stage/src/WindowsPlayer.wang"
    Write-Text $entry '@Version("1")'
    $null=& "$PSScriptRoot/stage-game.ps1" -Project $project -Stage $stage -Entry $entry -GameplayOnly:$Only
    $stage
}
function Refuse([string]$Case,[scriptblock]$Action) {
    try { $null=& $Action } catch { $script:bad++;return }
    throw "Accepted invalid damage prefab: $Case"
}
function Check-Stage([string]$Stage,[string]$Body) {
    $copy="$Stage/src/project"
    if ([IO.File]::ReadAllText("$copy/damage_binding.wang") -cne $Body) {throw 'Wrong staged factory'}
    if ([IO.File]::ReadAllText($binding) -cne $seed) {throw 'Staging wrote into project source'}
    $before=& $scan -Source $src -PackageRoot $project
    $quick=& $scan -Source $src -PackageRoot $project -DigestOnly
    $after=& $scan -Source $copy -PackageRoot $Stage
    if ($before.Digest -cne $after.Digest -or $quick.Digest -cne $after.Digest -or $before.Schema -cne $after.Schema) {
        throw 'Project, digest-only and staged sources disagree'
    }
    $before
}
try {
    $null=[IO.Directory]::CreateDirectory($assets)
    $null=[IO.Directory]::CreateDirectory($src)
    Write-Text $meta $manifest
    Write-Text $scene $world
    Write-Text "$src/gameplay.wang" '@Version("1")'
    $ordinary=Stage
    if ([IO.Path]::Exists("$ordinary/src/project/damage_binding.wang")) {throw 'Injected into ordinary template'}
    Write-Text $prefab $json
    Write-Text "$src/BMFontComp233.wang" 'pub class Pool { active: bool; }'
    Write-Text "$src/CustomFont.wang" 'pub class Pool { active: bool; }'
    Refuse 'missing seed' { Stage }
    $seed=& $helper -Project $project -SourceDirectory $src
    if (!$seed.Contains('return new Binding { pool: component.create(1, true, tiles, 16766044, 45, 5) };') -or
        !$seed.Contains('import "BMFontComp233.wang"') -or $seed.Contains('configure') -or
        !$seed.Contains('pub fn emit(') -or $seed.Contains('pub fn Measure(')) {
        throw 'Incorrect seed values'
    }
    Write-Text $binding $seed
    $first=Check-Stage (Stage) $seed
    Write-Text $prefab $json.Replace('32,33','0,255').Replace('"size":5','"size":24').Replace('45,','180,')
    $edited=Generate
    if (!$edited.Contains('tiles.Push(0);') -or !$edited.Contains('tiles.Push(255);') -or !$edited.Contains('180, 24)')) {
        throw 'Sprite or numeric changes missing'
    }
    $second=Check-Stage (Stage -Only) $edited
    if ($first.Digest -ceq $second.Digest -or $first.Schema -ceq $second.Schema) {throw 'Stale pool can migrate'}
    Write-Text $prefab $json.Replace('BMFontComp233','CustomFont')
    $custom=Generate
    if (!$custom.Contains('import "CustomFont.wang"')) {throw 'Custom script not selected'}
    $null=Check-Stage (Stage) $custom
    Write-Text $scene $world.Replace('true','false')
    $inactive=Generate
    if (!$inactive.Contains('component.create(1, false,')) {throw 'Inactive parent ignored'}
    foreach ($fn in 'hit','tick','emit') {
        if (!$inactive.Contains("if (false) { component.$fn(")) {throw "Inactive custom script can still call $fn"}
    }
    Write-Text $scene $world
    Write-Text $prefab $json.Replace('true','false')
    if (!(Generate).Contains('component.create(1, false,')) {throw 'Disabled component ignored'}
    foreach ($pair in @(
        @('32,33','32'), @('32,33','32,256'), @('32,33','32,33,34'), @('32,33','32,"33"'),
        @('true','1'), @('node','Node'), @('"node":1','"node":1,"node":0'), @('"node":1','"node":9'),
        @('"node":1','"node":-0'), @('"node":1','"node":2147483648'), @('"size":5','"size":5.0'),
        @('"size":5','"size":25'), @('"size":5','"size":0'), @('"size":5','"extra":10'),
        @('45,','181,'), @('45,','0,'), @('FFD45C','ffd45c'), @('FFD45C','FFD45G'),
        @('BMFontComp233','../x'), @('BMFontComp233','Missing'), @('BMFontComp233','main'),
        @('BMFontComp233','CustomFont\u0000'), @('BMFontComp233','damage_binding'), @('BMFontComp233','NUL'),
        @('BMFontComp233','中文'), @('BMFontComp233','name.1'), @('BMFontComp233','\u0043ustomFont'),
        @('prefab/1','prefab/2'), @('}',',"unexpected":1}'), @(',"size":5','')
    )) {
        Write-Text $prefab $json.Replace($pair[0],$pair[1])
        Refuse $pair[1] { Generate }
    }
    Write-Text $prefab ($json.PadRight(4000))
    if ((Generate) -cne $seed) {throw 'Trailing whitespace changed source'}
    Write-Text $prefab ($json.PadRight(4001))
    Refuse 'oversize' { Stage -Only }
    [IO.File]::WriteAllBytes($prefab,[byte[]]@(0xFF,0xFE))
    Refuse 'bad UTF-8' { Generate }
    [IO.File]::Delete($prefab)
    Refuse 'missing prefab' { Stage }
    Write-Text $prefab $json
    Write-Text $meta $manifest.Replace('demo2d','demo3d')
    Refuse 'wrong template' { Stage }
    Write-Text $meta $manifest
    if ($IsWindows) {
        foreach ($path in $prefab,$binding,"$src/BMFontComp233.wang",$scene) {
            $link="$root/alias"
            $null=New-Item -ItemType HardLink -Path $link -Target $path
            try { Refuse 'hard link' { Stage } } finally { [IO.File]::Delete($link) }
        }
    }
    $final=Check-Stage (Stage -Only) $seed
    if ($final.Digest -cne $first.Digest) {throw 'Recovery changed digest'}

    # A new prefab must never be silently accepted by a legacy component.
    $tween=$json.Replace('}',',"tween":"punch","power":100}')
    $component="$src/BMFontComp233.wang"
    $motion="$src/damage_motion.wang"
    $marker='// BlackEngine:damage-tween/1'
    Write-Text $prefab $tween
    [IO.File]::Copy("$PSScriptRoot/../packages/damage-motion/src/Lib.wang",$motion)
    Refuse 'legacy component with tween' { Stage }
    foreach ($line in " $marker","$marker extra",($marker+'0'),"$marker`n`0",$marker.ToLowerInvariant()) {
        Write-Text $component $line
        Refuse 'invalid marker' { Generate }
    }
    [IO.File]::Copy("$PSScriptRoot/../templates/damage-component.wang.in",$component,$true)
    Write-Text $prefab $tween.Replace('BMFontComp233','CustomFont').Replace('true','false')
    Refuse 'disabled legacy custom component' { Stage -Geometry }
    Write-Text "$src/CustomFont.wang" "// Custom`r`n$marker`r`npub class Pool { active: bool; }"
    $disabled=Generate
    if (!$disabled.Contains('component.create(1, false,') -or !$disabled.Contains('component.configure(pool, 1, 100);')) {
        throw 'Disabled tween should still configure the selected component'
    }
    Write-Text $prefab $json
    # The batch marker changes the render API independently of tween settings.
    # The factory and the hit/tick methods must still match the old prefab.
    $batch=Generate
    if (!$batch.Contains('pub fn Measure(') -or $batch.Contains('pub fn emit(') -or
        !$batch.Contains('return c.pool.Measure(index, used, ox, oy, w, h);') -or
        $batch.Contains('configure') -or
        $batch.Substring(0,$batch.IndexOf('pub fn Measure(')) -cne $seed.Substring(0,$seed.IndexOf('pub fn emit('))) {
        throw 'Batch rendering changed an existing prefab or selected the wrong API'
    }
    $null=Check-Stage (Stage -Geometry) $batch
    Write-Text $prefab $json.Replace('true','false')
    if (!(Generate).Contains('if (false) { return c.pool.Measure(')) {throw 'Disabled batch rendered glyphs'}
    foreach ($pair in @(
        @(',"tween":"punch"',''), @(',"power":100',''), @(',"size":5',''),
        @('tween','Tween'), @('power','Power'), @('punch','Punch'), @('punch','slide'), @('punch','punch '),
        @('"punch"','1'), @('"punch"','null'), @('100','"100"'), @('100','100.0'), @('100','1e2'),
        @('100','24'), @('100','201'), @('100','true'), @('100','null'),
        @('}',',"tween":"rise"}'), @('}',',"power":100}'), @('}',',"other":0}')
    )) {
        Write-Text $prefab $tween.Replace($pair[0],$pair[1])
        Refuse "invalid tween field: $($pair[0]) => $($pair[1])" { Generate }
    }
    $kind=0
    foreach ($preset in 'rise','punch','arc','bounce','wave','shake','burst') {
        Write-Text $prefab $tween.Replace('punch',$preset)
        if (!(Generate).Contains("component.configure(pool, $kind, 100);")) {throw "Wrong tween index for $preset"}
        $kind++
    }
    Write-Text $prefab $tween
    $punch=Generate
    $windows=Stage
    $baseShape=Check-Stage $windows $punch
    $null=Check-Stage (Stage -Geometry -Only) $punch
    Write-Text $prefab $tween.Replace('punch','arc')
    $arc=Check-Stage (Stage -Only) (Generate)
    if ($arc.Schema -ceq $baseShape.Schema -or $arc.Digest -ceq $baseShape.Digest) {throw 'Tween change missed by reload'}
    foreach ($strength in 25,200) {
        Write-Text $prefab $tween.Replace('100',"$strength")
        $body=Generate
        if (!$body.Contains("component.configure(pool, 1, $strength);")) {throw 'Wrong tween strength'}
        $scaled=Check-Stage (Stage -Geometry) $body
        if ($scaled.Schema -ceq $baseShape.Schema -or $scaled.Digest -ceq $baseShape.Digest) {throw 'Power change missed by reload'}
    }
    $staged="$windows/src/project"
    [IO.File]::Delete("$staged/damage_motion.wang")
    Refuse 'missing staged motion' { & $helper -Project $project -SourceDirectory $staged -RequireBinding }
    [IO.File]::Copy($motion,"$staged/damage_motion.wang")
    Write-Text "$staged/BMFontComp233.wang" 'pub class Pool { active: bool; }'
    Refuse 'missing staged marker' { & $helper -Project $project -SourceDirectory $staged -RequireBinding }
    if ($IsWindows) {
        $null=New-Item -ItemType HardLink -Path "$root/alias" -Target $motion
        try { Refuse 'linked motion' { Stage } } finally { [IO.File]::Delete("$root/alias") }
    }
    Write-Text $motion $marker
    Write-Text $prefab $tween.Replace('BMFontComp233','damage_motion')
    Refuse 'component named after motion helper' { Generate }
    [IO.File]::Delete($motion)
    Write-Text $prefab $tween.Replace('true','false')
    Refuse 'missing motion even when disabled' { Stage -Only }
    "PASS damage prefab stage: $bad refusals; legacy and 7 tweens, both player entries, full and gameplay-only, ancestors and fingerprints"
} finally {
    Close-BeRunCache $base
}
