#requires -Version 7.7
# Compile a Wang gameplay entry for the wang-embed Web ABI (BE-GAME/1).
# Produces gameplay.wasm = current Wang Release wasm runtime + BEWANG-BUNDLE/1
# marker + compiled Wang source bundle, plus the JS host ABI adapter.
param(
    [Parameter(Mandatory)][string]$Wang,
    [Parameter(Mandatory)][string]$Entry,
    [Parameter(Mandatory)][string]$Stage,
    [switch]$Sprites,
    [switch]$ProjectGameplay,
    [switch]$MiniGame,
    [ValidatePattern('\A[0-9a-f]{64}\z')][string]$HotSchema
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
. "$root/tools/wang.ps1"
Assert-BeWasmHost $Wang
$entryItem = Get-Item -LiteralPath $Entry -Force
if ($entryItem.PSIsContainer -or $entryItem.LinkType -or $entryItem.Length -lt 1 -or $entryItem.Length -gt 1048576) {
    throw 'Invalid Wang gameplay entry'
}
if (!(Test-Path -LiteralPath $Stage -PathType Container)) {
    throw "Stage directory missing: $Stage"
}
$work = Join-Path ([IO.Path]::GetTempPath()) ("be-game-wasm-" + [guid]::NewGuid().ToString('N'))
try {
    [void][IO.Directory]::CreateDirectory($work)
    $compileEntry = $entryItem.FullName
    if ($ProjectGameplay) {
        if ($MiniGame) { throw 'ProjectGameplay and MiniGame are separate entry modes' }
        $projectSourceDir = $entryItem.DirectoryName
        Copy-Item -LiteralPath "$root/src/game/GameProtocol.wang" -Destination "$projectSourceDir/WebGameProtocol.wang" -Force
        $apiText = [IO.File]::ReadAllText($entryItem.FullName)
        $versioned = $apiText -cmatch '(?m)^[ \t]*pub\s+fn\s+project_frame_api\s*\('
        $idleSafe = $apiText -cmatch '(?m)^[ \t]*pub\s+fn\s+project_idle_cache_safe\s*\('
        $frameBody = if ($versioned) {
@'
    api.project_frame(projectSession, input.ticks, input.buttons);
    const poses = protocol.ZeroPose();
    var i: int32 = 0;
    while (i < 68) { poses.Set(i, api.project_frame_value(projectSession, i)); i += 1; }
'@
        } else {
@'
    const poses = api.project_frame(projectSession, input.ticks, input.buttons);
'@
        }
        $spriteBody = ''
        if ($Sprites -and $versioned) {
            $spriteBody = @'
    const batchLen = api.project_sprites(session, 1920, 1080);
    var line = "BE-SPRITES/1 " + ToString(batchLen / 8);
    i = 0;
    while (i < batchLen) { line = line + " " + ToString(api.project_sprite_value(session, i)); i += 1; }
    Io.Println(line);
'@
        } elseif ($Sprites) {
            $spriteBody = @'
    const batch = api.project_sprites(session, 1920, 1080);
    var line = "BE-SPRITES/1 " + ToString(batch.Len() / 8);
    i = 0;
    while (i < batch.Len()) { line = line + " " + ToString(batch.Get(i)); i += 1; }
    Io.Println(line);
'@
        }
        $idleBody = if ($idleSafe) {
@'
    var idleSafe = "0";
    if (api.project_idle_cache_safe(projectSession)) { idleSafe = "1"; }
    Io.Println("BE-IDLE-CACHE/1 " + idleSafe);
'@
        } else { '' }
        $body = @"
import "PlayerGeometry.wang" as api;
import "WebGameProtocol.wang" as protocol;
@Version("1")
const projectSession = api.project_create();
fn main() {
    const input = protocol.ReadInput();
$frameBody
    Io.Println(protocol.PoseLine(poses));
$idleBody
$spriteBody
}
"@
        [IO.File]::WriteAllText("$projectSourceDir/WangWasmEntry.wang", $body)
        Push-Location $projectSourceDir
        try {
            $log = & $Wang build 'WangWasmEntry.wang' '--target' 'wasm' '--mode' 'app' '-o' $work 2>&1
            if ($LASTEXITCODE -ne 0) { throw "Wang project wasm build failed: $($log -join ' ')" }
        } finally { Pop-Location }
    } elseif ($MiniGame) {
        Copy-Item -LiteralPath "$root/src/game/GameProtocol.wang" -Destination "$Stage/protocol.wang" -Force
        $apiText = [IO.File]::ReadAllText($entryItem.FullName)
        $body = @'
import "PlayerGeometry.wang" as api;
import "../protocol.wang" as protocol;
@Version("1")
fn main() {
    const steps = protocol.AppendTape("be-game.tape", protocol.DecodeTape());
    const session = api.project_create();
    var i: int32 = 0;
    while (i < steps.Len()) {
        const step = steps.Get(i);
        api.project_frame(session, step.ticks, step.buttons);
        i += 1;
    }
    if (steps.Len() == 0) { api.project_frame(session, 0, 0); }
    const poses = protocol.ZeroPose();
    i = 0;
    while (i < 68) { poses.Set(i, api.project_frame_value(session, i)); i += 1; }
    Io.Println(protocol.PoseLine(poses));
    const batchLen = api.project_sprites(session, 1920, 1080);
    var line = "BE-SPRITES/1 " + ToString(batchLen / 8);
    i = 0;
    while (i < batchLen) { line = line + " " + ToString(api.project_sprite_value(session, i)); i += 1; }
    Io.Println(line);
}
'@
        [IO.File]::WriteAllText("$Stage/src/WangWasmEntry.wang", $body)
        Push-Location $Stage
        try {
            $log = & $Wang build 'src/WangWasmEntry.wang' '--target' 'wasm' '--mode' 'app' '-o' $work 2>&1
            if ($LASTEXITCODE -ne 0) { throw "Wang mini-game wasm build failed: $($log -join ' ')" }
        } finally { Pop-Location }
    } else {
        $log = & $Wang build $compileEntry '--target' 'wasm' '--mode' 'app' '-o' $work 2>&1
        if ($LASTEXITCODE -ne 0) { throw "Wang wasm gameplay build failed: $($log -join ' ')" }
    }
    $runtimePath = Join-Path $work 'wang_wasm.wasm'
    $bundlePath = Join-Path $work 'bundle.json'
    if (!(Test-Path -LiteralPath $runtimePath -PathType Leaf) -or !(Test-Path -LiteralPath $bundlePath -PathType Leaf)) {
        throw 'Wang wasm build missing wang_wasm.wasm or bundle.json'
    }
    $runtime = [IO.File]::ReadAllBytes($runtimePath)
    if ($runtime.Length -lt 8 -or $runtime[0] -ne 0 -or $runtime[1] -ne 97 -or $runtime[2] -ne 115 -or $runtime[3] -ne 109) {
        throw 'Runtime is not WebAssembly'
    }
    $bundle = [IO.File]::ReadAllBytes($bundlePath)
    $marker = [Text.Encoding]::UTF8.GetBytes("`nBEWANG-BUNDLE/1`n")
    $combined = [byte[]]::new($runtime.Length + $marker.Length + $bundle.Length)
    [Buffer]::BlockCopy($runtime, 0, $combined, 0, $runtime.Length)
    [Buffer]::BlockCopy($marker, 0, $combined, $runtime.Length, $marker.Length)
    [Buffer]::BlockCopy($bundle, 0, $combined, $runtime.Length + $marker.Length, $bundle.Length)
    $dest = Join-Path $Stage 'gameplay.wasm'
    $temp = "$dest.$([guid]::NewGuid().ToString('N')).tmp"
    [IO.File]::WriteAllBytes($temp, $combined)
    [IO.File]::Move($temp, $dest, $true)
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'gameplay.mjs') -Destination (Join-Path $Stage 'gameplay.mjs') -Force
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'game.mjs') -Destination (Join-Path $Stage 'game.mjs') -Force
    if ($MiniGame) {
        $gen = @(node "$root/minigame/package-gameplay.mjs" $Stage 2>&1)
        if ($LASTEXITCODE -ne 0) { throw "Mini-game gameplay.js generation failed: $($gen -join ' ')" }
    }
    $meta = Get-Content -Raw -LiteralPath (Join-Path $work 'wang.pack.json') | ConvertFrom-Json
    if ($meta.target -cne 'wasm') { throw 'Unexpected wang pack target' }
    [ordered]@{
        ok = $true
        target = 'wang-embed-wasm/1'
        abi = 'BE-GAME/1'
        wasmBytes = $combined.Length
        bundleBytes = $bundle.Length
        glueSha256 = (Get-FileHash -LiteralPath (Join-Path $Stage 'gameplay.mjs') -Algorithm SHA256).Hash.ToLowerInvariant()
        sprites = [bool]$Sprites
        miniGame = [bool]$MiniGame
        projectGameplay = [bool]$ProjectGameplay
    } | ConvertTo-Json -Compress
} finally {
    if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force }
}
