#requires -Version 7.5
# Produce private, user-editable copies and real candidate module artifacts.
param([switch]$Framework)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
$d=($Framework ? 'wf-' : 'ws-')+[guid]::NewGuid().ToString('N').Substring(0,10)
$out=(New-Item -ItemType Directory "$root/build/web/$d").FullName
"Reload fixtures: $out"
function Compile([int]$Version,[string]$Failure) {
    $log="$out/$name-$Version.log"
    & pwsh -NoProfile -File "$PSScriptRoot/build-reload.ps1" -Project $p -Profile "$d-$name" -Generation $Version *> $log
    $status=$LASTEXITCODE
    $tail=Get-Content $log | Select-Object -Last 7
    $tail
    if (!$Failure) {
        if ($status) {throw "Generation $Version failed"}
    } elseif (!$status -or [IO.File]::Exists("$root/build/web/dev-$d-$name/game-$Version.bewang") -or !($tail -match $Failure)) {
        throw "Expected generation $Version rejection: $Failure"
    }
}
foreach ($name in 'islands','garden-v2') {
    $sprite=$name -eq 'garden-v2'
    $p="$out/$name"
    if ($Framework) {
        $template=$sprite ? 'demo2d' : 'demo3d'
        & "$root/tools/new-framework-game.ps1" -Template $template -Project $p
    } else {
        [void](New-Item -ItemType Directory $p)
        foreach ($item in 'assets','src','game.settings.json','player.settings.json','blackengine.project.json','wang.toml') {
            Copy-Item -Recurse -LiteralPath "$root/build/$name/$item" -Destination $p
        }
    }
    $json=Get-Content "$p/game.settings.json" -Raw | ConvertFrom-Json
    $json.speed=2
    $json | ConvertTo-Json | Set-Content "$p/game.settings.json"
    Compile 0
    if ($Framework) {
        # The game always asks fw to mirror the controls. Edit only its
        # installed implementation for G1, rejection cases G2/G3 and G5.
        $movement="$p/vendor/Framework233-BlackEngine/src/input.wang"
        $pattern='return keys + ((keys / a) % 2 - (keys / b) % 2) * (b - a);'
        $change='return keys;'
        $layout='pub class Actions {'
    } else {
        $movement=$sprite ? "$p/src/main.wang" : "$p/src/Demo3d.wang"
        $pattern=$sprite ? 'dx * MOVE_SPEED * dt' : 'inp.dx * 4.8 * dt'
        $change=$pattern+' * 2.0'
        $layout='speed: int64;'
    }
    $source=[IO.File]::ReadAllText($movement)
    if (!$source.Contains($pattern)) {throw 'Expected official movement code'}
    $modified=$source.Replace($pattern,$change)
    [IO.File]::WriteAllText($movement,$modified)
    Compile 1
    $entry="$p/src/gameplay.wang"
    $game=[IO.File]::ReadAllText($entry)
    $testPath=$Framework ? $movement : $entry
    $valid=$Framework ? $modified : $game
    if (!$valid.Contains($layout)) {throw 'Expected gameplay class layout'}
    [IO.File]::WriteAllText($testPath,$valid.Replace($layout,$layout+' extra: int64;'))
    Compile 2 'schema changed'
    [IO.File]::WriteAllText($testPath,$valid+[char]10+'pub fn broken(')
    Compile 3 'Wang check failed'
    [IO.File]::WriteAllText($testPath,$valid)
    $result=$sprite ? 'return p.batch;' : 'return out;'
    if (!$game.Contains($result)) {throw 'Expected sprite or pose return'}
    [IO.File]::WriteAllText($entry,$game.Replace($result,'const broken: List<float64> = List.New(); return broken;'))
    Compile 4
    [IO.File]::WriteAllText($entry,$game)
    $recovery=$Framework ? $source : $source.Replace($pattern,$pattern+' * 0.5')
    [IO.File]::WriteAllText($movement,$recovery)
    Compile 5
}
"Run: node web/verify-reload.mjs $d"
