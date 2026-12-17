#requires -Version 7.7
param([switch]$BuildOnly)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
. "$root/tools/wang.ps1"
$wang=Get-Wang
$out="$root/build/web/particles"
foreach ($path in "$root/build","$root/build/web",$out,"$out/reference") {
    if ([IO.Directory]::CreateDirectory($path).Attributes -band [IO.FileAttributes]::ReparsePoint) {
        throw "Linked particle evidence directory: $path"
    }
}
$lock=[IO.File]::Open("$out/.particles-lock",'OpenOrCreate','ReadWrite','None')
$run=$null
Push-Location -LiteralPath $root
try {
    $run=New-BeRunCache
    $work=$run.FullName
    if (!$BuildOnly) {
        $node=(Get-Command node.exe -CommandType Application | Select-Object -First 1).Source
        try { Invoke-BeProcess $node @('-e',"require.resolve('playwright-core',{paths:['./web']})") 30 }
        catch { throw "Set NODE_PATH to the directory containing playwright-core: $_" }
    }
    "Web particle evidence: $out"
    # The first world burst starts inside the demo3d deck. Identical Canvas
    # settings project it 23 pixels below center, in front of all geometry.
    $ref=[IO.Directory]::CreateDirectory("$work/reference").FullName
    Copy-Item -LiteralPath "$root/src/particles/vfx.wang","$root/src/particles/player_emitter.wang" -Destination $ref
    @'
import "player_emitter.wang" as fx;
@version("1")
fn main() {
    let e = fx.create(233, false, 24, 48, 48, 0, -230, 0, 16758861);
    Io.Println(fx.hash(e));
    var i: int64 = 0;
    while (i < 2200) {
        i = fx.advance(e, 1);
        Assert(i > 0);
        Io.Println(fx.hash(e));
    }
}
'@ | Set-Content -LiteralPath "$ref/reference.wang" -Encoding utf8NoBOM
    $hashes=@(Invoke-BeProcess $wang @('run',"$ref/reference.wang") 600)
    if ($hashes.Count -ne 2201 -or ($hashes -cnotmatch '^\d+$')) {throw 'Invalid VFX1 reference'}
    $hashes | Set-Content -LiteralPath "$ref/hashes.txt" -Encoding ascii
    [IO.File]::Move("$ref/hashes.txt","$out/reference/hashes.txt",$true)
    foreach ($game in 'demo3d','demo2d') {
        $project="$work/$game"
        & "$root/tools/templates.ps1" -Action Create -Id $game -ScenePreset gameplay -Project $project
        $variants=$game -eq 'demo3d' ? @('control3d','world3d','canvas3d') : @('control2d','canvas2d')
        foreach ($variant in $variants) {
            $fx=[ordered]@{format='blackengine.particles/1';enabled=($variant -notlike 'control*')
                canvas=($variant -ne 'world3d');seed=233;count=48;life=48;interval=24;x=0;y=-230;z=0;rgb='FFB84D'}
            $fx | ConvertTo-Json | Set-Content -LiteralPath "$project/assets/particles.json" -Encoding utf8NoBOM
            "Building $variant"
            try {
                & "$root/tools/player.ps1" web -Project $project -OutDir "$out/$variant" *> "$work/$variant.log"
            } finally {
                if ([IO.File]::Exists("$work/$variant.log")) {
                    [IO.File]::Move("$work/$variant.log","$out/$variant.log",$true)
                }
            }
            if (!(Test-Path -LiteralPath "$out/$variant/index.html") -or
                (Test-Path -LiteralPath "$out/$variant/particles.mjs") -ne $fx.enabled) {
                throw "Incorrect WebGPU particle build: $out/$variant.log"
            }
            [IO.File]::Move("$project/assets/particles.json","$out/reference/$variant.json",$true)
        }
    }
    if ($BuildOnly) { "Run: node web/verify-particles.mjs $out";return }
    try { Invoke-BeProcess $node @("$PSScriptRoot/verify-particles.mjs",$out) 600 }
    catch { throw "WebGPU particle verification failed in $out. $_" }
} finally {
    Pop-Location
    $lock.Dispose()
    if ($run) { Close-BeRunCache $run }
}
