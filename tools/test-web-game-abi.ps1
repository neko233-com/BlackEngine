#requires -Version 7.7
# Headless gate for the -Game wang-embed Web ABI (BE-GAME/1).
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Push-Location $root
try {
    . ./scripts/guard.ps1
    $wang = Get-Wang
    $out = "$([IO.Path]::GetTempPath())be-web-game-$([guid]::NewGuid().ToString('N'))"
    $bundle = @(& "$PSScriptRoot/pack-web.ps1" -Game -Hud player-position -Entry "$root/web/examples/GameDemo.wang" `
        -BaseScene "$root/build/scene-check.bemesh" `
        -Identity @{applicationId='org.blackengine.game.demo';version='1.0.0';build=1;title='Demo'} `
        -Quality ultra -OutDir $out) 2>&1
    if ($LASTEXITCODE -ne 0) { throw "Game package failed: $($bundle -join ' ')" }
    $verify = @(node web/verify-player.mjs $out 2>&1) -join "`n"
    if ($LASTEXITCODE -ne 0 -or $verify -notmatch 'Wang project ABI OK') { throw "Game ABI verify failed: $verify" }
    $html = [IO.File]::ReadAllText("$out/index.html")
    if (!$html.Contains('data-player-position-hud')) { throw 'Position HUD was not included in the Web player' }
    $nodeTests = @(node --test web/gameplay.test.mjs 2>&1) -join "`n"
    if ($LASTEXITCODE -ne 0 -or $nodeTests -notmatch 'pass 4') { throw "gameplay.mjs tests failed: $nodeTests" }
    $hudTests = @(node --test web/position-hud.test.mjs 2>&1) -join "`n"
    if ($LASTEXITCODE -ne 0 -or $hudTests -notmatch 'pass 1') { throw "position HUD tests failed: $hudTests" }
    [ordered]@{ ok = $true; abi = 'BE-GAME/1'; wasmBytes = (Get-Item "$out/gameplay.wasm").Length; verify = ($verify -split "`n")[1] } | ConvertTo-Json -Compress
} finally {
    if ($out -and (Test-Path -LiteralPath $out)) { Remove-Item -LiteralPath $out -Recurse -Force }
    Pop-Location
}
