#requires -Version 7.5
# Exercise packaged hosts, not the source override in verify-gamepads.mjs.
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
Push-Location -LiteralPath $root
try {
    & node --test web/gamepads.test.mjs
    if ($LASTEXITCODE) { throw 'Gamepad host tests failed' }
    & node -e "require.resolve('playwright-core',{paths:['./web']})"
    if ($LASTEXITCODE) { throw 'Set NODE_PATH to the directory containing playwright-core' }
    $run=[guid]::NewGuid().ToString('N')
    $base=[IO.Directory]::CreateDirectory("$root/build/web/gamepads-$run").FullName
    "Web gamepad projects and evidence: $base"
    $profile=@{
        format='be.gamepad/1';left=2;right=1;south=0;east=64;lb=0;rb=0
        lt=16;rt=32;ls=18;rs=2;aimRight=2
    } | ConvertTo-Json -Compress
    foreach ($mode in 'packed','custom') {
        $dir=[IO.Directory]::CreateDirectory("$base/$mode").FullName
        foreach ($id in 'demo2d','demo3d') {
            $project="$dir/$id"
            & "$root/tools/templates.ps1" -Action Create -Id $id -ScenePreset gameplay -Project $project *> "$dir/$id-create.log"
            if (![IO.File]::Exists("$project/blackengine.project.json")) { throw "Create failed: $dir/$id-create.log" }
            if ($mode -eq 'custom') { [IO.File]::WriteAllText("$project/gamepad.settings.json",$profile) }
            & "$root/tools/player.ps1" web -Project $project -OutDir "$dir/$id-site" *> "$dir/$id-build.log"
            if ($LASTEXITCODE -or ![IO.File]::Exists("$dir/$id-site/game.mjs")) { throw "Build failed: $dir/$id-build.log" }
        }
        & node web/verify-gamepads.mjs "$dir/evidence" "$dir/demo2d-site" "$dir/demo3d-site" "--$mode"
        if ($LASTEXITCODE) { throw "Edge gamepad verification failed: $dir" }
    }
} finally { Pop-Location }
