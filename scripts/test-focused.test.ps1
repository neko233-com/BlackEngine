#requires -Version 7.7
# Focused regression for change planning, strict rejection and paired results.
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
. "$PSScriptRoot/guard.ps1"
. "$PSScriptRoot/test-impact.ps1"
. "$PSScriptRoot/test-focused.ps1"
$run=New-BeRunCache
try {
    $dir=$run.FullName
    foreach ($path in 'src/core','src/animation','tests/fixtures/visual','build/shots') {
        [void][IO.Directory]::CreateDirectory("$dir/$path")
    }
    [IO.File]::WriteAllText("$dir/src/core/object_pool.wang",'')
    [IO.File]::WriteAllText("$dir/src/animation/frame_anim.wang",'import "../core/object_pool.wang" as pool;')
    [IO.File]::WriteAllText("$dir/tests/frame_anim.test.wang",'import "../src/animation/frame_anim.wang" as fa;')
    [IO.File]::WriteAllText("$dir/tests/object_pool.test.wang",'import "../src/core/object_pool.wang" as pool;')
    [IO.File]::WriteAllText("$dir/tests/unrelated.test.wang",'')
    $one=Get-BeEnginePlan $dir @('src/core/object_pool.wang')
    if (($one.tests -join ',') -cne 'tests/frame_anim.test.wang:frame_pool,tests/object_pool.test.wang') {
        throw 'Wrong transitive selection'
    }
    $both=Get-BeEnginePlan $dir @('src/core/object_pool.wang','tests/frame_anim.test.wang','src/unmatched.wang')
    if ($both.tests[0] -cne 'tests/frame_anim.test.wang' -or $both.unmatched[0] -cne 'src/unmatched.wang') {
        throw 'A full-file change must override its caller filter and expose missing coverage'
    }
    Copy-BeFocusedInputs $dir "$dir/selected" @('frame_anim.test.wang')
    if (!(Test-Path "$dir/selected/src/core/object_pool.wang") -or (Test-Path "$dir/selected/tests/unrelated.test.wang")) {
        throw 'Incorrect isolated dependencies'
    }
    Push-Location $dir
    try {
        [IO.File]::WriteAllText("$dir/tests/fixtures/visual/urp-full.png",'fixture')
        [IO.File]::WriteAllText("$dir/build/shots/urp-full.png",'fixture')
        Test-BeRenderedFrames 'urp_pipeline.test.wang' 'full_png'
        [IO.File]::WriteAllText("$dir/build/shots/urp-full.png",'changed')
        try {
            Test-BeRenderedFrames 'urp_pipeline.test.wang' 'full_png'
            throw 'Changed frame passed'
        } catch { if ($_.Exception.Message -notlike 'Renderer changed*') { throw } }
        Test-BeRenderedFrames 'urp_pipeline.test.wang' 'rejects'
    } finally { Pop-Location }

    foreach ($bad in 'object_pool:','object_pool:*','tests/../tests/object_pool.test.wang') {
        try {
            & "$root/tools/be.ps1" test $bad
            throw 'Unsafe test selection was accepted'
        } catch { if ($_.Exception.Message -notmatch 'Expected an existing|Use a nonempty') { throw } }
    }
    try {
        & "$root/tools/be.ps1" test 'object_pool:no_such_be_test_12345'
        throw 'An empty match passed'
    } catch { if ($_.Exception.Message -notmatch 'object_pool.test.wang interpreter failed') { throw } }
    'PASS selection, staging, golden frames, invalid selectors and empty matches'
} finally { Close-BeRunCache $run }
