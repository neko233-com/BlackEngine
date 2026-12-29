#requires -Version 7.7
# Selection only. All compiler paths below contain inert text.
$ErrorActionPreference='Stop'
. "$PSScriptRoot/guard.ps1"

function Assert-CompilerRefusal([scriptblock]$Action,[string]$Reason) {
    try { $null=& $Action } catch { if ($_.Exception.Message -match $Reason) {return}; throw }
    throw "Expected compiler selection to fail ($Reason)"
}
function Assert-CompilerPath([string]$Expected) {
    if ((Get-Command Get-Wang).Parameters.ContainsKey("CppEmitter")) {throw "Retired C++ selection parameter"}
    if ((Get-Wang) -cne $Expected) {
        throw "Unexpected compiler, expected $Expected"
    }
}
function Assert-AuthoringCompiler([string]$Requested,[string]$Expected,[string]$Failure) {
    # Exercise the real command hosts up to dispatch. The leased guard below
    # reports the executable instead of launching any process.
    $reason=if ($Failure) { $Failure } else { 'compiler-probe=' + [regex]::Escape($Expected) + '$' }
    $archive={ & "$tools/build-wanglib.ps1" -Source $sample -DryRun -WangExe $Requested }
    if ($Failure) { Assert-CompilerRefusal $archive $reason }
    elseif ((& $archive).Wang -cne $Expected) { throw "Module archive selected a different compiler (installed=$([bool](Get-BeInstalledBundle)))" }
    Assert-CompilerRefusal { & "$tools/package-graph.ps1" -Path $sample -WangExe $Requested } $reason
    Assert-CompilerRefusal { & "$tools/library-export.ps1" -Source $sample -Out "$base/export" -WangExe $Requested } $reason
    Assert-CompilerRefusal { & "$engine/pm/build.ps1" -WangExe $Requested } $reason
}
function Assert-CrossCompiler {
    # A deliberately missing -Kiri stops both scripts before process launch.
    $env:WANG_EXE=$override
    [IO.File]::WriteAllText("$engine/build/wang-linux-x64",'obsolete')
    foreach ($target in 'windows','linux') {
        $cross="$tools/cross-$target.ps1"
        $settings=@{Entry='tools/wang.ps1';Kiri="$base/no-kiri"}
        $env:WANG_LINUX_EXE=$null
        Assert-CompilerRefusal { & $cross @settings } 'WANG_LINUX_EXE'
        $env:WANG_LINUX_EXE=$release
        Assert-CompilerRefusal { & $cross @settings -WangLinux "$base/missing" } 'Linux Wang binary not found'
        $env:WANG_LINUX_EXE="$base/missing"
        Assert-CompilerRefusal { & $cross @settings -WangLinux $release } 'Kiri binary not found'
        Assert-CompilerRefusal { & $cross @settings -NoBuild } 'Kiri binary not found'
    }
    $env:WANG_LINUX_EXE=$release
    $plan="$base/kiri.json"
    & "$PSScriptRoot/verify-kiri.ps1" -Scope Linux -DryRun -OutFile $plan -WangExe "$base/missing" 6>$null
    $bad=Get-Content -Raw -LiteralPath $plan | ConvertFrom-Json
    if ($bad.wangExe -or !($bad.failedReasons -match 'wang-linux-binary')) {throw 'Kiri silently replaced the invalid explicit compiler'}
    & "$PSScriptRoot/verify-kiri.ps1" -Scope Linux -DryRun -OutFile $plan 6>$null
    $good=Get-Content -Raw -LiteralPath $plan | ConvertFrom-Json
    if ($good.wangExe -cne $release) {throw 'Kiri did not prefer WANG_LINUX_EXE over WANG_EXE'}
}

$lease=New-BeRunCache
$before=@($env:WANG_EXE,$env:WANG_HOME,$env:PATH,$env:BLACKENGINE_BUNDLE,$env:BLACKENGINE_RUNTIME_ROOT,$env:BLACKENGINE_OFFLINE,$env:WANG_LINUX_EXE,$env:HOME)
try {
    $base=$lease.FullName
    $engine=Join-Path $base '引擎 tree'
    $tools=Join-Path $engine 'tools'
    $scripts=[IO.Directory]::CreateDirectory("$engine/scripts").FullName
    $null=[IO.Directory]::CreateDirectory("$tools/bootstrap")
    foreach ($name in 'guard.ps1','platform.ps1','build-cache.ps1') {
        Copy-Item -LiteralPath "$PSScriptRoot/$name" -Destination $scripts
    }
    foreach ($name in 'wang.ps1','resolve-gui.ps1','demo-repos.ps1','bootstrap/runtime.ps1','bootstrap/apps.ps1','bootstrap/overlay.ps1','package-graph.ps1','library-export.ps1','build-wanglib.ps1',
        'test-framework-project.ps1','test-auto-gi.ps1','auto-gi-debug.ps1','cross-linux.ps1','cross-windows.ps1') {
        Copy-Item -LiteralPath "$PSScriptRoot/../tools/$name" -Destination "$tools/$name"
    }
    $null=[IO.Directory]::CreateDirectory("$engine/pm")
    Copy-Item -LiteralPath "$PSScriptRoot/../pm/build.ps1" -Destination "$engine/pm"
    $sample=[IO.Directory]::CreateDirectory("$base/sample").FullName
    [IO.File]::WriteAllText("$sample/wang.toml",'[package]')
    Add-Content -LiteralPath "$scripts/guard.ps1" -Value @'

function Invoke-BeProcess([string]$FilePath) { throw "compiler-probe=$FilePath" }
'@
    $editorTools=[IO.Directory]::CreateDirectory("$engine/editor/tools").FullName
    Copy-Item -LiteralPath "$PSScriptRoot/../editor/tools/resolve-compiler.ps1" -Destination $editorTools
    $editorPin=Get-Content -LiteralPath "$PSScriptRoot/../editor/wang-release.json" -Raw | ConvertFrom-Json -AsHashtable
    function Set-EditorResolverFixture([string]$Compiler) {
        $platform=Get-BeHostTriple
        $editorPin.assets[$platform]=@{
            archive='editor-fixture'
            compilerSha256=(Get-FileHash -LiteralPath $Compiler).Hash.ToLowerInvariant()
        }
        [IO.File]::WriteAllText("$engine/editor/wang-release.json",($editorPin|ConvertTo-Json -Compress -Depth 5))
    }
    $env:BLACKENGINE_BUNDLE=$null
    $env:BLACKENGINE_RUNTIME_ROOT=Join-Path $base 'runtime'
    $env:BLACKENGINE_OFFLINE='1'
    $env:WANG_EXE=$null
    $env:HOME="$base/profile"
    $env:PATH=[IO.Directory]::CreateDirectory("$base/bin").FullName
    $native=Get-BeExecutableName wang
    $wrong=if ($IsWindows) {'wang'} else {'wang.exe'}
    $release=Join-Path $env:PATH $native
    $override=Join-Path $base "编译器 自选/$native"
    $demo=Join-Path $tools 'demo-repos.ps1'
    foreach ($file in @($override,"$base/wang/target/release/$native","$base/wang/target/debug/$native",
            "$base/wang/target/release/$wrong","$engine/build/toolchain/workflows/wang.exe","$engine/build/toolchain/wang.exe")) {
        $null=[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($file))
        [IO.File]::WriteAllText($file,'not a compiler')
        if (!$IsWindows) { [IO.File]::SetUnixFileMode($file,[IO.UnixFileMode]'UserRead,UserExecute') }
    }
    & {
        . "$editorTools/resolve-compiler.ps1"
        Assert-CompilerRefusal {Get-Wang} 'Missing global'

        Assert-CompilerRefusal {& $demo -Action Check -Root $base} 'Missing global'
        Assert-CompilerRefusal {& "$tools/test-framework-project.ps1"} 'Missing global'
        if (!@(& $demo -Action List -Root $base).Count) {throw 'Demo listing must not require a compiler'}
        [IO.File]::WriteAllText($release,'global')
        if (!$IsWindows) {
            [IO.File]::SetUnixFileMode($release,[IO.UnixFileMode]'UserRead')
            Assert-CompilerRefusal {Get-Wang} 'Missing global'
            [IO.File]::SetUnixFileMode($release,[IO.UnixFileMode]'UserRead,UserExecute')
        }
        Set-EditorResolverFixture $release
        Assert-CompilerPath $release
        $notExecutable=Join-Path $base 'not-a-compiler.txt'
        [IO.File]::WriteAllText($notExecutable,'not executable')
        Assert-CompilerRefusal {Get-Wang -WangExe $notExecutable} 'Invalid WANG_EXE'
        foreach ($probe in 'auto-gi-debug.ps1','test-auto-gi.ps1') {
            Assert-CompilerRefusal {& "$tools/$probe"} ('compiler-probe='+[regex]::Escape($release)+'$')
            if ($env:WANG_EXE) { throw "$probe leaked its compiler selection" }
        }
        if ((Resolve-EditorCompiler) -cne $release) {throw 'Editor did not select the global compiler'}
        Assert-CompilerRefusal {Get-Wang -WangExe $base} 'Invalid WANG_EXE'
        Assert-CrossCompiler
        $env:WANG_EXE=$override
        Assert-CompilerPath $override
        Assert-AuthoringCompiler $release $release
        Assert-AuthoringCompiler "$base/missing-explicit" '' 'Invalid WANG_EXE'
        if ((Resolve-EditorCompiler $release) -cne $release) {throw 'Explicit editor path did not win'}
        if ((Resolve-EditorCompiler $override) -cne $override) {throw 'Source editor ignored the explicit compiler'}
        if ((Resolve-PublishedEditorCompiler $release) -cne $release) {throw 'Distribution rejected matching release'}
        Assert-CompilerRefusal {Resolve-PublishedEditorCompiler $override} 'published Wang'
        $env:WANG_EXE="$base/missing"
        Assert-CompilerRefusal {Get-Wang} 'Missing global'

        Assert-CompilerRefusal {& $demo -Action Check -Root $base} 'Invalid WANG_EXE'

        # The player Check delegates to templates. Observe its selected path
        # without running a compiler, exporting a project, or contacting Git.
        $player='BlackEngine-demo-ios'
        $project=[IO.Directory]::CreateDirectory("$base/$player").FullName
        [IO.File]::WriteAllText("$tools/templates.ps1",@'
param([string]$Action,[string]$Project)
. "$PSScriptRoot/wang.ps1"
if (Test-Path -LiteralPath "$Project/fail") {throw 'simulated template error'}
[IO.File]::WriteAllText("$Project/compiler.txt",(Get-Wang))
'@)
        $prior=$env:WANG_EXE
        $null=& $demo -Action Check -Root $base -Repos $player -Wang $override
        if ([IO.File]::ReadAllText("$project/compiler.txt") -cne $override -or $env:WANG_EXE -cne $prior) {
            throw 'Demo override was not passed to the player or escaped this call'
        }
        Assert-CompilerRefusal {& $demo -Action Check -Root $base -Wang "$base/absent"} 'Invalid WANG_EXE'
        [IO.File]::WriteAllText("$project/fail",'')
        Assert-CompilerRefusal {& $demo -Action Check -Root $base -Repos $player -Wang $override} 'Demo check failed'
        [IO.File]::Delete("$project/fail")
        if ($env:WANG_EXE -cne $prior) {throw 'Failed demo override escaped this call'}

        # Isolate resolver routing from the separate real bootstrap tests.
        # Valid minimal be.desktop/1 fixture lock with bundled ModulePack.
        Copy-Item -LiteralPath "$PSScriptRoot/../editor/wang.toml" -Destination "$engine/editor/wang.toml"
        Copy-Item -LiteralPath "$PSScriptRoot/../editor/wang.lock" -Destination "$engine/editor/wang.lock"
        . "$tools/resolve-gui.ps1"
        . "$tools/bootstrap/runtime.ps1"
        $guiPin=Read-BeGuiPin ([IO.File]::ReadAllText("$engine/editor/wang.toml")) ([IO.File]::ReadAllText("$engine/editor/wang.lock"))
        $target=Get-BeBootstrapTarget
        $env:BLACKENGINE_BUNDLE=[IO.Directory]::CreateDirectory("$base/bundle").FullName
        $pinned=Join-Path $env:BLACKENGINE_BUNDLE $native
        [IO.File]::WriteAllText($pinned,'pinned')
        Set-EditorResolverFixture $pinned
        $binDir=[IO.Directory]::CreateDirectory("$env:BLACKENGINE_BUNDLE/bin").FullName
        $mpFile=if ($IsWindows) { 'ModulePack.exe' } else { 'ModulePack' }
        $pwshBin=Join-Path $PSHOME $(if ($IsWindows) { 'pwsh.exe' } else { 'pwsh' })
        $mpPath=Join-Path $binDir $mpFile
        Copy-Item -LiteralPath $pwshBin -Destination $mpPath -Force
        if (!$IsWindows) { [IO.File]::SetUnixFileMode($mpPath, [IO.File]::GetUnixFileMode($pwshBin)) }
        $mpBytes=([IO.FileInfo]$mpPath).Length
        $mpHash=(Get-FileHash -Algorithm SHA256 -LiteralPath $mpPath).Hash.ToLowerInvariant()
        $manifest=@{
            schema='be.desktop/1'; target=$target; release='0.4.0'
            compiler=$pinned; hash=(Get-FileHash -LiteralPath $pinned).Hash
            gui=@{git=$guiPin.Git; tag=$guiPin.Tag; commit=$guiPin.Commit; tree=('0'*64); file=(Get-BeRuntimeAsset 'gui' $target $guiPin); sha256=('b'*64); bytes=1}
            wang=@{file=(Get-BeRuntimeAsset 'wang' $target $guiPin); sha256=('a'*64); bytes=6}
            apps=@{'module-pack'=@{file=$mpFile; sha256=$mpHash; bytes=$mpBytes}}
        }
        [IO.File]::WriteAllText("$env:BLACKENGINE_BUNDLE/runtime.json",($manifest | ConvertTo-Json -Depth 5))
        [IO.File]::WriteAllText("$tools/bootstrap.ps1",@'
param($Bundle,$Root,$Action,$Jobs,$Mirror,[switch]$Offline)
$record=[IO.File]::ReadAllText("$Bundle/runtime.json") | ConvertFrom-Json
if (!$Offline -or (Get-FileHash -LiteralPath $record.compiler).Hash -cne $record.hash) { throw 'Fixture pin mismatch' }
@{ok=$true;wangHome=$Root;wangExe=$record.compiler} | ConvertTo-Json -Compress
'@)
        $env:WANG_EXE=$override
        Assert-CompilerPath $pinned
        Assert-AuthoringCompiler $release $pinned
        $env:WANG_EXE="$base/missing-environment"
        Assert-AuthoringCompiler "$base/missing-explicit" $pinned
        if ((Resolve-EditorCompiler $release) -cne $pinned -or (Resolve-EditorCompiler) -cne $pinned) {
            throw 'Editor bypassed the installed compiler'
        }
        $null=& $demo -Action Check -Root $base -Repos $player -Wang $release
        if ([IO.File]::ReadAllText("$project/compiler.txt") -cne $pinned) {throw 'Demo bypassed installed compiler'}
        [IO.File]::WriteAllText($pinned,'broken')
        Assert-AuthoringCompiler $release '' 'Fixture pin mismatch'
        Assert-CompilerRefusal {Get-Wang} 'Fixture pin mismatch'
        Assert-CompilerRefusal {Resolve-EditorCompiler $release} 'Fixture pin mismatch'
        Assert-CompilerRefusal {& $demo -Action Check -Root $base -Wang $override} 'Fixture pin mismatch'
    }
    @{resolver='ok';host=Get-BeHostTriple;demo=$true;editor=$true;authoring=$true;crossSelection=$true;installed='mock';compilerRuns=0} | ConvertTo-Json -Compress
} finally {
    $env:WANG_EXE,$env:WANG_HOME,$env:PATH,$env:BLACKENGINE_BUNDLE,$env:BLACKENGINE_RUNTIME_ROOT,$env:BLACKENGINE_OFFLINE,$env:WANG_LINUX_EXE,$env:HOME=$before
    Close-BeRunCache $lease
}
