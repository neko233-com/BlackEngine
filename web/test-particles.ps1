#requires -Version 7.5
param([switch]$BuildOnly)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
. "$root/tools/wang.ps1"
$wang=Get-Wang
Push-Location -LiteralPath $root
try {
    if (!$BuildOnly) {
        & node -e "require.resolve('playwright-core',{paths:['./web']})"
        if ($LASTEXITCODE) {throw 'Set NODE_PATH to the directory containing playwright-core'}
    }
    $out=[IO.Directory]::CreateDirectory("$root/build/web/particles-$([guid]::NewGuid().ToString('N'))").FullName
    "Web particle evidence: $out"
    # The first world burst starts inside the demo3d deck. Identical Canvas
    # settings project it 23 pixels below center, in front of all geometry.
    $ref=[IO.Directory]::CreateDirectory("$out/reference").FullName
    Copy-Item -LiteralPath "$root/src/particles/vfx.wang","$root/src/particles/player_emitter.wang" -Destination $ref
    @'
import "player_emitter.wang" as fx;
@Version("1")
fn main() {
    const e = fx.create(233, false, 24, 48, 48, 0, -230, 0, 16758861);
    Io.Println(fx.hash(e));
    var i: int64 = 0;
    while (i < 2200) {
        i = fx.advance(e, 1);
        Assert(i > 0);
        Io.Println(fx.hash(e));
    }
}
'@ | Set-Content -LiteralPath "$ref/reference.wang" -Encoding utf8NoBOM
    $hashes=@(& $wang run "$ref/reference.wang")
    if ($LASTEXITCODE -or $hashes.Count -ne 2201 -or ($hashes -cnotmatch '^\d+$')) {throw 'Invalid VFX1 reference'}
    $hashes | Set-Content -LiteralPath "$ref/hashes.txt" -Encoding ascii
    foreach ($game in 'demo3d','demo2d') {
        $project="$out/$game"
        & "$root/tools/templates.ps1" -Action Create -Id $game -ScenePreset gameplay -Project $project
        $variants=$game -eq 'demo3d' ? @('control3d','world3d','canvas3d') : @('control2d','canvas2d')
        foreach ($variant in $variants) {
            $fx=[ordered]@{format='blackengine.particles/1';enabled=($variant -notlike 'control*')
                canvas=($variant -ne 'world3d');seed=233;count=48;life=48;interval=24;x=0;y=-230;z=0;rgb='FFB84D'}
            $fx | ConvertTo-Json | Set-Content -LiteralPath "$project/assets/particles.json" -Encoding utf8NoBOM
            "Building $variant"
            & "$root/tools/player.ps1" web -Project $project -OutDir "$out/$variant" *> "$out/$variant.log"
            if ($LASTEXITCODE -or !(Test-Path -LiteralPath "$out/$variant/index.html") -or
                (Test-Path -LiteralPath "$out/$variant/particles.mjs") -ne $fx.enabled) {
                throw "Incorrect WebGPU particle build: $out/$variant.log"
            }
            Copy-Item -LiteralPath "$project/assets/particles.json" -Destination "$ref/$variant.json"
        }
    }
    if ($BuildOnly) { "Run: node web/verify-particles.mjs $out";return }
    & node "$PSScriptRoot/verify-particles.mjs" $out
    if ($LASTEXITCODE) {throw "WebGPU particle verification failed: $out"}
} finally {Pop-Location}
