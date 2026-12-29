#requires -Version 7.7
# Smoke the real import roots without building a player or starting a window.
$ErrorActionPreference='Stop'
. "$PSScriptRoot/wang.ps1"
$compiler=Get-Wang
$engine=Split-Path -Parent $PSScriptRoot
$run=New-BeRunCache
try {
    $base=$run.FullName
    $project="$base/project"
    $null=[IO.Directory]::CreateDirectory("$project/src")
    $null=[IO.Directory]::CreateDirectory("$project/assets")
    [IO.File]::WriteAllText("$project/blackengine.project.json",'{"format":"blackengine.project/1","template":"demo3d","gameplay":"src/gameplay.wang"}')
    [IO.File]::WriteAllText("$project/src/gameplay.wang",@'
@Version("1")
pub class Session { speed:int64; }
pub fn start(speed:int64)->Session { return new Session{speed:speed}; }
pub fn frame(session:Session,ticks:int64,keys:int64)->List<float64> { return List.New(); }
'@)
    foreach ($enabled in $false,$true) {
        $stage="$base/player-$enabled"
        $entry="$stage/src/PlayerGeometry.wang"
        $null=[IO.Directory]::CreateDirectory("$stage/src/particles")
        Copy-Item -LiteralPath "$engine/src/particles/PlayerEmitter.wang" -Destination "$stage/src/particles"
        [IO.File]::WriteAllText("$stage/wang.toml",('[package]','name = "trial"','version = "0.1.0"','entry = "src/PlayerGeometry.wang"','[dependencies]') -join [char]10)
        $fx=[ordered]@{format='blackengine.particles/1';enabled=$enabled;canvas=$false;seed=233;count=48;life=48;interval=24;x=0;y=1000;z=0;rgb='FFB84D'}
        [IO.File]::WriteAllText("$project/assets/particles.json",($fx | ConvertTo-Json -Compress))
        [IO.File]::WriteAllText($entry,@'
@Version("1")
fn main() {
    const h=project_vfx_create(0,233,48,48,24,0,1000,0,16758861);
    AssertEq(project_vfx_advance(h,8,1),8);
    AssertEq(project_vfx_hash(h),2065112692);
    AssertEq(project_vfx_draw(h).Len(),336);
    Io.Println("VFX1 OK");
}
'@)
        if (!$enabled) { [IO.File]::WriteAllText($entry,'@Version("1") fn main() {}') }
        & "$PSScriptRoot/stage-game.ps1" -Project $project -Stage $stage -Entry $entry
        if ([IO.File]::Exists("$stage/packages/vfx/src/Vfx.wang") -ne $enabled) { throw 'Unexpected VFX package selection' }
        $graph=Invoke-BeProcess $compiler @('package-graph',$entry,'--json') 40 -SlotWaitSeconds 25 | ConvertFrom-Json
        if (!$graph.ok -or ($graph.graph.modules.file -ccontains 'packages/vfx/src/Vfx.wang') -ne $enabled) { throw 'Unexpected staged VFX closure' }
        if (!$enabled) { continue }
        $result=Invoke-BeProcess $compiler @('run',$entry) 40 -SlotWaitSeconds 25
        if ($result -cne 'VFX1 OK') { throw 'Staged VFX1 replay mismatch' }
        $target="$stage/packages/vfx/src/Vfx.wang"
        [IO.File]::AppendAllText($target,' ')
        try { & "$PSScriptRoot/stage-vfx.ps1" -Stage $stage;throw 'Unexpected replacement of conflicting particle input' }
        catch { if ($_.Exception.Message -notmatch 'Conflicting staged particle source') { throw } }
    }
    $consumer="$base/graph"
    $null=[IO.Directory]::CreateDirectory($consumer)
    $relative=[IO.Path]::GetRelativePath($consumer,"$engine/packages/BlackEngine-VFXGraph").Replace('\','/')
    if ([IO.Path]::IsPathRooted($relative)) { throw 'Expected a local workspace test cache' }
    [IO.File]::WriteAllText("$consumer/wang.toml",('[package]','name = "probe"','version = "0.1.0"','entry = "main.wang"','[dependencies]',('graph = { path = "'+$relative+'" }')) -join [char]10)
    [IO.File]::WriteAllText("$consumer/main.wang",@'
import graph;
@Version("1")
fn main() {
    const effect=graph.Read(graph.Sparks());
    Assert(effect.ok && effect.Send("Hit",1,1,0,0,0) && effect.Step(12));
    Assert(effect.Draw(1000));
    AssertEq(effect.stream.Len(),294);
    Io.Println(effect.Hash());
}
'@)
    $query=Invoke-BeProcess $compiler @('package-graph',$consumer,'--json') 40 -SlotWaitSeconds 25 | ConvertFrom-Json
    if (!$query.ok -or $query.graph.packages.name -cnotcontains 'blackengine-vfx' -or
        $query.graph.packages.name -cnotcontains 'blackengine-vfx-graph') { throw 'VFXGraph dependency not resolved' }
    $built=Invoke-BeBuildBin -Wang $compiler -Entry "$consumer/main.wang" -OutDir "$base/bin" -Root $consumer `
        -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 120 -SlotWaitSeconds 25
    $hash=Invoke-BeProcess $built.Exe.FullName @() 30 -SlotWaitSeconds 25
    if ($hash -cne '1153008816') { throw "Unexpected graph hash: $hash" }
    [ordered]@{ok=$true;particlesEnabled=$true;disabledOmitted=$true;stageConflictRejected=$true;graphPackages=$query.graph.packages.Count;hash=$hash} | ConvertTo-Json -Compress
} finally { Close-BeRunCache $run }
