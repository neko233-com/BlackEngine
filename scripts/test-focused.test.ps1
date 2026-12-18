#requires -Version 7.5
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
    [IO.File]::WriteAllText("$dir/src/core/ObjectPool.wang",'')
    [IO.File]::WriteAllText("$dir/src/animation/FrameAnim.wang",'import "../core/ObjectPool.wang" as pool;')
    [IO.File]::WriteAllText("$dir/tests/FrameAnim.test.wang",'import "../src/animation/FrameAnim.wang" as fa;')
    [IO.File]::WriteAllText("$dir/tests/ObjectPool.test.wang",'import "../src/core/ObjectPool.wang" as pool;')
    [IO.File]::WriteAllText("$dir/tests/unrelated.test.wang",'')
    $one=Get-BeEnginePlan $dir @('src/core/ObjectPool.wang')
    if (($one.tests -join ',') -cne 'tests/FrameAnim.test.wang:frame_pool,tests/ObjectPool.test.wang') {
        throw 'Wrong transitive selection'
    }
    $both=Get-BeEnginePlan $dir @('src/core/ObjectPool.wang','tests/FrameAnim.test.wang','src/unmatched.wang')
    if ($both.tests[0] -cne 'tests/FrameAnim.test.wang' -or $both.unmatched[0] -cne 'src/unmatched.wang') {
        throw 'A full-file change must override its caller filter and expose missing coverage'
    }
    Copy-BeFocusedInputs $dir "$dir/selected" @('FrameAnim.test.wang')
    if (!(Test-Path "$dir/selected/src/core/ObjectPool.wang") -or (Test-Path "$dir/selected/tests/unrelated.test.wang")) {
        throw 'Incorrect isolated dependencies'
    }
    Push-Location $dir
    try {
        [IO.File]::WriteAllText("$dir/tests/fixtures/visual/urp-full.png",'fixture')
        [IO.File]::WriteAllText("$dir/build/shots/urp-full.png",'fixture')
        Test-BeRenderedFrames 'UrpPipeline.test.wang' 'full_png'
        [IO.File]::WriteAllText("$dir/build/shots/urp-full.png",'changed')
        try {
            Test-BeRenderedFrames 'UrpPipeline.test.wang' 'full_png'
            throw 'Changed frame passed'
        } catch { if ($_.Exception.Message -notlike 'Renderer changed*') { throw } }
        Test-BeRenderedFrames 'UrpPipeline.test.wang' 'rejects'
    } finally { Pop-Location }

    foreach ($bad in 'object_pool:','object_pool:*','tests/../tests/ObjectPool.test.wang') {
        try {
            & "$root/tools/be.ps1" test $bad
            throw 'Unsafe test selection was accepted'
        } catch { if ($_.Exception.Message -notmatch 'Expected an existing|Use a nonempty') { throw } }
    }
    try {
        & "$root/tools/be.ps1" test 'object_pool:no_such_be_test_12345'
        throw 'An empty match passed'
    } catch { if ($_.Exception.Message -notmatch 'ObjectPool.test.wang interpreter failed') { throw } }
    'PASS selection, staging, golden frames, invalid selectors and empty matches'
} finally { Close-BeRunCache $run }
