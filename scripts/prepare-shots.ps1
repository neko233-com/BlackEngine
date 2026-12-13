#requires -Version 7.4
# Nine external fixtures in visual_verify.default_manifest. The other three
# are rendered by the engine-frame and URP tests in the interpreter suite.
param([switch]$Force)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
. "$root/tools/wang.ps1"
$wang = Get-Wang
$fixtures = [ordered]@{
    'demo_cube' = @('cube')
    'demo_ui' = @('ui')
    'demo_platform' = @('platform-soft')
    'editor/run_editor' = @('editor')
    'tools/editor_reference' = @('editor_ui')
    'game/run_mario' = @('mario-1-prejump','mario-2-airborne','mario-3-final')
    'tools/player_reference' = @('cube-interp')
}
Push-Location $root
try {
    [IO.Directory]::CreateDirectory("$root/build/shots") | Out-Null
    foreach ($name in $fixtures.Keys) {
        $paths = @($fixtures[$name] | ForEach-Object { "build/shots/$_.png" })
        if (!$Force -and !($paths | Where-Object { !(Test-Path -LiteralPath $_ -PathType Leaf) })) { continue }
        $log = "$root/build/shot-$(Split-Path $name -Leaf).log"
        "rendering $name ($log)"
        if ($name -eq 'tools/player_reference') {
            & $wang run "src/$name.wang" *> $log
        } else {
            $out = "$root/build/shot-$(Split-Path $name -Leaf)"
            & $wang build-bin "src/$name.wang" --backend native --no-plugins -o $out *> $log
            if ($LASTEXITCODE) { throw "Native shot build failed: $log" }
            & "$out/blackengine.exe" *>> $log
        }
        if ($LASTEXITCODE) { throw "Shot generation failed: $log" }
        foreach ($path in $paths) {
            if (!(Test-Path -LiteralPath $path -PathType Leaf)) { throw "Missing shot $path" }
        }
    }
} finally { Pop-Location }
