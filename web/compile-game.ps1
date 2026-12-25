#requires -Version 7.7
# Compile a Wang gameplay entry for the wang-embed Web ABI (BE-GAME/1).
# Produces gameplay.wasm = current Wang Release wasm runtime + BEWANG-BUNDLE/1
# marker + compiled Wang source bundle, plus the JS host ABI adapter.
param(
    [Parameter(Mandatory)][string]$Wang,
    [Parameter(Mandatory)][string]$Entry,
    [Parameter(Mandatory)][string]$Stage,
    [switch]$Sprites,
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
    if ($MiniGame) {
        Copy-Item -LiteralPath "$root/src/game/GameProtocol.wang" -Destination "$Stage/protocol.wang" -Force
        $apiText = [IO.File]::ReadAllText($entryItem.FullName)
        $body = @'
import "PlayerGeometry.wang" as api;
import "../protocol.wang" as protocol;
@Version("1")
fn main() {
    let steps = protocol.AppendTape("be-game.tape", protocol.DecodeTape());
    let session = api.project_create();
    var i: int32 = 0;
    while (i < steps.Len()) {
        let step = steps.Get(i);
        api.project_frame(session, step.ticks, step.buttons);
        i += 1;
    }
    if (steps.Len() == 0) { api.project_frame(session, 0, 0); }
    let poses = protocol.ZeroPose();
    i = 0;
    while (i < 68) { poses.Set(i, api.project_frame_value(session, i)); i += 1; }
    Io.Println(protocol.PoseLine(poses));
    let batchLen = api.project_sprites(session, 1920, 1080);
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
    } | ConvertTo-Json -Compress
} finally {
    if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force }
}
