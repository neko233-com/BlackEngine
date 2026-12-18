#requires -Version 7.5
# No changes to an existing game, dist or persistent browser profile.
# -Repack exercises a single release output directory rather than the developer UI.
param([switch]$Repack)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
$id='pfx-'+[guid]::NewGuid().ToString('N').Substring(0,12)
$out=(New-Item -ItemType Directory "$root/build/web/$id").FullName
Write-Host "Particle evidence: $out"

function New-Fixture([string]$name) {
    $project="$out/$name"
    $null=& "$root/tools/templates.ps1" -Action Create -Id $name -ScenePreset gameplay -Project $project
    $asset="$project/assets/particles.json"
    if (Test-Path -LiteralPath $asset) { throw 'Expected a fresh gameplay template' }
    [ordered]@{format='blackengine.particles/1';enabled=$true;canvas=($name -eq 'demo2d')
        seed=233;count=48;life=48;interval=24;x=0;y=1000;z=0;rgb='FFB84D'} |
        ConvertTo-Json | Set-Content -LiteralPath $asset -Encoding utf8NoBOM
    $project
}

if ($Repack) {
    $p=New-Fixture demo3d
    $asset=(Get-Item -LiteralPath "$p/assets/particles.json").FullName
    $saved=Join-Path $out 'saved-emitter.json'
    foreach ($variant in 'on','missing','restored') {
        if ($variant -eq 'missing') { [IO.File]::Move($asset,$saved) }
        if ($variant -eq 'restored') { [IO.File]::Move($saved,$asset) }
        Write-Host "Release: $variant"
        & "$root/tools/player.ps1" web -Project $p -OutDir "$out/site" *> "$out/$variant.log"
        if ($LASTEXITCODE) { throw "Failed release: $out/$variant.log" }
        & node "$PSScriptRoot/verify-particle-reload.mjs" $id $variant
        if ($LASTEXITCODE) { throw "Bad particle repack: $variant" }
    }
    return
}

function Compile([string]$name,[int]$generation) {
    $log="$out/$name-$generation.log"
    & pwsh -NoProfile -File "$PSScriptRoot/build-reload.ps1" -Project "$out/$name" -Profile "$id-$name" -Generation $generation *> $log
    if ($generation -lt 2) {
        if ($LASTEXITCODE) { throw "Build failed: $log" }
    } elseif (!$LASTEXITCODE -or (Test-Path -LiteralPath "$root/build/web/dev-$id-$name/game-$generation.bewang") -or
        !(Select-String -LiteralPath $log -SimpleMatch 'Reload requires a new profile: particles changed' -Quiet)) {
        throw "Expected the new emitter configuration to require a new profile: $log"
    }
}

foreach ($name in 'demo3d','demo2d') {
    $p=New-Fixture $name
    Write-Host "Development: $name"
    Compile $name 0
    $sprites=$name -eq 'demo2d'
    $file=$sprites ? "$p/src/main.wang" : "$p/src/Demo3d.wang"
    $src=[IO.File]::ReadAllText($file)
    $pattern=$sprites ? 'dx * MOVE_SPEED * dt' : 'inp.dx * 4.8 * dt'
    if (!$src.Contains($pattern)) { throw 'Unexpected template movement code' }
    [IO.File]::WriteAllText($file,$src.Replace($pattern,$pattern+' * 2.0'))
    Compile $name 1
    $asset="$p/assets/particles.json"
    $initial=[IO.File]::ReadAllText($asset)
    [IO.File]::WriteAllText($asset,$initial.Replace('FFB84D','00FA33'))
    try { Compile $name 2 } finally { [IO.File]::WriteAllText($asset,$initial) }
}
Write-Host "Replay: node web/verify-particle-reload.mjs $id"
& node "$PSScriptRoot/verify-particle-reload.mjs" $id
if ($LASTEXITCODE) { throw "Particle reload test failed: $out" }
