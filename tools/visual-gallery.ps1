#requires -Version 7.4
# BlackEngine complete headless visual verification (no window, no GPU, no input).
# Renders every software-renderable frame into build/shots, then verifies the
# full manifest (PNG signature + IHDR + size + decoded pixels + frame_hash +
# non-black). Safe to run while the desktop is in use.
param(
    [switch]$Force,
    [switch]$HeaderOnly,
    [switch]$SkipFixtures
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'wang.ps1')
$wang = Get-Wang

Push-Location $root
try {
    [IO.Directory]::CreateDirectory("$root/build/shots") | Out-Null

    if (-not $SkipFixtures) {
        if ($Force) {
            & "$root/scripts/prepare-shots.ps1" -Force
        } else {
            & "$root/scripts/prepare-shots.ps1"
        }
        if ($LASTEXITCODE) { throw 'prepare-shots failed' }
    }

    "== text / texture demo =="
    & $wang build-bin src/demo_texture.wang --backend native --no-plugins -o build/demo-texture | Out-Host
    if ($LASTEXITCODE) { throw 'demo_texture build failed' }
    & "$root/build/demo-texture/blackengine.exe"
    if ($LASTEXITCODE) { throw 'demo_texture run failed' }

    "== visual gallery =="
    & $wang build-bin src/tools/visual_gallery.wang --backend native --no-plugins -o build/gallery | Out-Host
    if ($LASTEXITCODE) { throw 'visual_gallery build failed' }
    & "$root/build/gallery/blackengine.exe" --out build/shots
    if ($LASTEXITCODE) { throw 'visual_gallery run failed' }

    "== subsystem shot tests (native) =="
    $shotTests = @(
        'engine_frame', 'urp_pipeline', 'frame_debugger', 'frame_anim',
        'nature', 'physics_debug', 'spine_streamer', 'unity_chan_probe'
    )
    foreach ($name in $shotTests) {
        & $wang test "tests/$name.test.wang" -j 1 --native | Out-Host
        if ($LASTEXITCODE) { throw "$name.test.wang failed" }
    }

    "== full visual verification =="
    & $wang build-bin src/tools/visual_check.wang --backend native --no-plugins -o build/visual-check | Out-Host
    if ($LASTEXITCODE) { throw 'visual_check build failed' }
    $checkArgs = @('--manifest', 'full', '--out', 'build/shots/visual-report.txt')
    if (-not $HeaderOnly) { $checkArgs = @('--decode') + $checkArgs }
    & "$root/build/visual-check/blackengine.exe" @checkArgs
    $code = $LASTEXITCODE
    if ($code) { throw "visual_check reported failures (exit $code); see build/shots/visual-report.txt" }
    & "$PSScriptRoot/visual-contact-sheet.ps1"
    if ($LASTEXITCODE) { throw 'visual-contact-sheet failed' }
    "visual gallery gate green (report: build/shots/visual-report.txt)"
}
finally { Pop-Location }