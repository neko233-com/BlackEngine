#requires -Version 7.7
# Headless gate for the -Game wang-embed Web ABI (BE-GAME/1).
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Push-Location $root
try {
    . ./scripts/guard.ps1
    $wang = Get-Wang
    $out = "$([IO.Path]::GetTempPath())be-web-game-$([guid]::NewGuid().ToString('N'))"
    $sceneFixture = "$([IO.Path]::GetTempPath())be-web-scene-$([guid]::NewGuid().ToString('N')).bemesh"
    & "$PSScriptRoot/cook-scene.ps1" -Scene "$root/assets/player.scene.json" -OutFile $sceneFixture
    if (!(Test-Path -LiteralPath $sceneFixture)) { throw 'Could not cook the Web ABI scene fixture' }
    $bundle = @(& "$PSScriptRoot/pack-web.ps1" -Game -Hud player-position -Entry "$root/web/examples/GameDemo.wang" `
        -BaseScene $sceneFixture `
        -Identity @{applicationId='org.blackengine.game.demo';version='1.0.0';build=1;title='Demo'} `
        -Quality ultra -OutDir $out) 2>&1
    if ($LASTEXITCODE -ne 0) { throw "Game package failed: $($bundle -join ' ')" }
    $verify = @(node web/verify-player.mjs $out 2>&1) -join "`n"
    if ($LASTEXITCODE -ne 0 -or $verify -notmatch 'Wang project ABI OK') { throw "Game ABI verify failed: $verify" }
    $html = [IO.File]::ReadAllText("$out/index.html")
    if (!$html.Contains('data-player-position-hud')) { throw 'Position HUD was not included in the Web player' }
    $previousStage = $env:BE_PRELOAD_STAGE
    $previousFrames = $env:BE_FRAME_STAGE
    try {
        $env:BE_PRELOAD_STAGE = $out
        $env:BE_FRAME_STAGE = Join-Path $out "frame-scheduler"
        Invoke-BeProcess $wang @("build","$root/tests/fixtures/FrameSchedulerWeb.wang","--target","wasm","--mode","app","-o",$env:BE_FRAME_STAGE) 600 | Out-Null
        $assetTests = @(node --test web/asset_cache.test.mjs 2>&1) -join "`n"
        if ($LASTEXITCODE -ne 0 -or $assetTests -notmatch "pass 5") { throw "Web asset dispatch failed: $assetTests" }
    } finally {
        $env:BE_PRELOAD_STAGE = $previousStage
        $env:BE_FRAME_STAGE = $previousFrames
    }
    $nodeTests = @(node --test web/gameplay.test.mjs 2>&1) -join "`n"
    if ($LASTEXITCODE -ne 0 -or $nodeTests -notmatch 'pass 6') { throw "gameplay.mjs tests failed: $nodeTests" }
    $hudTests = @(node --test web/position-hud.test.mjs 2>&1) -join "`n"
    if ($LASTEXITCODE -ne 0 -or $hudTests -notmatch 'pass 1') { throw "position HUD tests failed: $hudTests" }
    $sessionDir=Join-Path $out 'persistent-session'
    [void][IO.Directory]::CreateDirectory($sessionDir)
    $sessionEntry=Join-Path $sessionDir 'PlayerGeometry.wang'
    Copy-Item -LiteralPath "$PSScriptRoot/fixtures/web-frame-session/PlayerGeometry.wang" -Destination $sessionEntry
    $sessionBuild=@(& "$root/web/compile-game.ps1" -Wang $wang -Entry $sessionEntry -Stage $sessionDir -ProjectGameplay 2>&1)
    if ($LASTEXITCODE -ne 0) { throw "Persistent Web session build failed: $($sessionBuild -join ' ')" }
    $sessionVerify=@(node web/verify-frame-session.mjs "$sessionDir/gameplay.wasm" 2>&1) -join "`n"
    if ($LASTEXITCODE -ne 0 -or $sessionVerify -notmatch '"ok":true') { throw "Persistent Web session failed: $sessionVerify" }
    [ordered]@{ ok = $true; abi = 'BE-GAME/1 + Wang Wasm ABI v2'; wasmBytes = (Get-Item "$out/gameplay.wasm").Length;
        verify = ($verify -split "`n")[1]; session = ($sessionVerify | ConvertFrom-Json) } | ConvertTo-Json -Depth 4 -Compress
} finally {
    if ($out -and (Test-Path -LiteralPath $out)) { Remove-Item -LiteralPath $out -Recurse -Force }
    if ($sceneFixture -and (Test-Path -LiteralPath $sceneFixture)) { Remove-Item -LiteralPath $sceneFixture -Force }
    Pop-Location
}
