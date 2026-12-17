#requires -Version 7.5
# Optional Editor-created QA projects use the same sparse override as this probe.
param([string]$Custom2D,[string]$Custom3D,[switch]$Reload)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
$override=@{}
if ($Custom2D) { $override.demo2d=(Resolve-Path -LiteralPath $Custom2D).Path }
if ($Custom3D) { $override.demo3d=(Resolve-Path -LiteralPath $Custom3D).Path }
Push-Location -LiteralPath $root
try {
    & node --test web/keyboard.test.mjs web/gamepads.test.mjs
    if ($LASTEXITCODE) { throw 'Input host tests failed' }
    & node -e "require.resolve('playwright-core',{paths:['./web']})"
    if ($LASTEXITCODE) { throw 'Set NODE_PATH to the directory containing playwright-core' }
    $run=[guid]::NewGuid().ToString('N')
    $base=[IO.Directory]::CreateDirectory("$root/build/web/keyboard-$run").FullName
    "Web keyboard projects and evidence: $base"
    $profile='{"format":"be.keyboard/1","KeyA":0,"KeyJ":1,"KeyK":18}'
    foreach ($mode in 'default','custom') {
        $dir=[IO.Directory]::CreateDirectory("$base/$mode").FullName
        foreach ($id in 'demo2d','demo3d') {
            if ($mode -eq 'custom' -and $override[$id]) {
                $project=$override[$id]
            } else {
                $project="$dir/$id"
                & "$root/tools/templates.ps1" -Action Create -Id $id -ScenePreset gameplay -Project $project *> "$dir/$id-create.log"
                if (![IO.File]::Exists("$project/blackengine.project.json")) { throw "Create failed: $dir/$id-create.log" }
                if ($mode -eq 'custom') { [IO.File]::WriteAllText("$project/keyboard.settings.json",$profile) }
            }
            & "$root/tools/player.ps1" web -Project $project -OutDir "$dir/$id-site" *> "$dir/$id-build.log"
            if ($LASTEXITCODE -or ![IO.File]::Exists("$dir/$id-site/game.mjs")) { throw "Build failed: $dir/$id-build.log" }
        }
        & node web/verify-keyboard.mjs "$dir/evidence" "$dir/demo2d-site" "$dir/demo3d-site" "--$mode"
        if ($LASTEXITCODE) { throw "Edge keyboard verification failed: $dir" }
    }
    if ($Reload) {
        # Never edit caller-supplied projects. Use the isolated default project.
        $project="$base/default/demo3d"
        $preview=@{Project=$project;Profile="keyboard-$run"}
        & "$PSScriptRoot/build-reload.ps1" @preview -Generation 0 *> "$base/reload.log"
        [IO.File]::WriteAllText("$project/keyboard.settings.json",$profile)
        try {
            & "$PSScriptRoot/build-reload.ps1" @preview -Generation 1
            throw 'Reload accepted a stale keyboard map'
        } catch {
            if ($_.Exception.Message -cne 'Reload requires a new profile: keyboard changed') { throw }
        } finally {
            [IO.File]::Delete("$project/keyboard.settings.json")
        }
        if ([IO.File]::Exists("$root/build/web/dev-keyboard-$run/game-1.bewang")) { throw 'Stale generation published' }
        & "$PSScriptRoot/build-reload.ps1" @preview -Generation 1 *> "$base/restored.log"
        "PASS Web keyboard reload rejection and recovery"
    }
} finally { Pop-Location }
