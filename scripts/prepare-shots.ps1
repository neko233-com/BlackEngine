#requires -Version 7.5
# Nine external fixtures in visual_verify.default_manifest. The other three
# are rendered by the engine-frame and URP tests in the interpreter suite.
param(
    [switch]$Force,
    [string]$ProjectRoot = (Split-Path -Parent $PSScriptRoot),
    [ValidateRange(1, 86400)][int]$TimeoutSeconds = 600
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/guard.ps1"
$wang = Get-Wang
$root = (Get-Item -LiteralPath $ProjectRoot).FullName
$fixtures = [ordered]@{
    'demo_cube' = @('cube')
    'demo_ui' = @('ui')
    'demo_platform' = @('platform-soft')
    'editor/run_editor' = @('editor')
    'tools/editor_reference' = @('editor_ui')
    'game/run_mario' = @('mario-1-prejump','mario-2-airborne','mario-3-final')
    'tools/player_reference' = @('cube-interp')
}

# Don't leave executables or Wang's internal toolchain cache in build/shots.
# Only publish requested PNGs after successful rendering in a fresh project.
$destination = Join-Path $root 'build/shots'
$run = New-BeRunCache
$entered = $false
try {
    $work = New-Item -ItemType Directory -Path (Join-Path $run.FullName 'build-shots')
    foreach ($item in 'wang.toml','src') {
        Copy-Item -LiteralPath (Join-Path $root $item) -Destination $work.FullName -Recurse
    }
    Push-Location $work.FullName
    $entered = $true
    New-Item -ItemType Directory -Path 'build/shots' | Out-Null
    [IO.Directory]::CreateDirectory($destination) | Out-Null
    foreach ($name in $fixtures.Keys) {
        $paths = @($fixtures[$name] | ForEach-Object { "$_.png" })
        $missing = @($paths | Where-Object { $Force -or !(Test-Path -LiteralPath (Join-Path $destination $_) -PathType Leaf) })
        if (!$missing.Count) { continue }
        "rendering $name"
        if ($name -eq 'tools/player_reference') {
            Invoke-BeProcess $wang @('run', "src/$name.wang") $TimeoutSeconds
        } else {
            $out = Join-Path $work.FullName "build/shot-$(Split-Path $name -Leaf)"
            Invoke-BeBuildBin -Wang $wang -Entry "src/$name.wang" -OutDir $out -Root $work.FullName -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds $TimeoutSeconds
            Invoke-BeProcess (Join-Path $out (Get-BeExecutableName 'blackengine')) -TimeoutSeconds $TimeoutSeconds
        }
        foreach ($path in $paths) {
            if (!(Test-Path -LiteralPath "build/shots/$path" -PathType Leaf)) { throw "Missing shot $path" }
        }
        foreach ($path in $missing) {
            Copy-Item -LiteralPath "build/shots/$path" -Destination (Join-Path $destination $path) -Force:$Force
        }
    }
} finally {
    if ($entered) { Pop-Location }
    Close-BeRunCache $run
}
