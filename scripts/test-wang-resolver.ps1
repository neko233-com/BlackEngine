#requires -Version 7.7
# Exact qualified compiler readiness plus isolated routing-only probes.
param([string]$VerifiedCompiler=$env:WANG_EXE)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/guard.ps1"
. "$PSScriptRoot/scoped-wang.ps1"
$repo=Split-Path $PSScriptRoot
$target=Get-BeScopedHostTarget
if ($target -cnotin @('macos-arm64','linux-x64')) {
    try { Get-BeScopedWang $repo $target; throw "Unexpected admitted target" } catch { if ($_.Exception.Message -notmatch "not yet qualified"){throw} }
    @{resolver='unsupported';host=$target;compilerRuns=0}|ConvertTo-Json -Compress
    return
}
$verified=Get-Wang -WangExe $VerifiedCompiler
$scope=Get-BeScopedWang $repo $target
$version=(& $verified --version | Out-String).Trim()
if($LASTEXITCODE -ne 0 -or $version -cne "wang 1.0.11"){throw "Expected actual exact compiler version"}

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
    foreach ($name in 'guard.ps1','platform.ps1','build-cache.ps1','scoped-wang.ps1') {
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
    Copy-Item -LiteralPath "$repo/editor/wang-release.json","$repo/editor/wang-compiler-targets.json" -Destination "$engine/editor"
    Copy-Item -LiteralPath "$repo/editor/wang-target-receipts" -Destination "$engine/editor" -Recurse
    Copy-Item -LiteralPath "$repo/tools/blackengine-version.ps1" -Destination "$engine/tools"
    Copy-Item -LiteralPath "$repo/blackengine-module.toml","$repo/wang.toml" -Destination $engine
    function Copy-VerifiedCompiler([string]$Destination) {
        $dir=[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Destination)).FullName
        if([IO.File]::Exists($Destination)){[IO.File]::Delete($Destination)}
        [IO.File]::Copy($verified,$Destination,$false)
        if(!$IsWindows){[IO.File]::SetUnixFileMode($Destination,[IO.UnixFileMode]'UserRead,UserExecute')}
        if($scope.asset.hostSha256){
            [IO.File]::Copy((Join-Path ([IO.Path]::GetDirectoryName($verified)) 'libwang_host.dylib'),(Join-Path $dir 'libwang_host.dylib'),$true)
        }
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
        Assert-CompilerRefusal {Get-Wang} "exact scoped Wang 1.0.11 compiler bytes"
        Copy-VerifiedCompiler $release
        Assert-CompilerPath $release
        # An unknown second key cannot hide behind the selected valid target.
        $scopePath="$engine/editor/wang-compiler-targets.json"
        $scopeText=[IO.File]::ReadAllText($scopePath)
        $other=if($target -ceq 'macos-arm64'){'linux-x64'}else{'macos-arm64'}
        try {
            [IO.File]::WriteAllText($scopePath,$scopeText.Replace($other,'unknown-target'))
            Assert-CompilerRefusal {Get-Wang} 'Invalid scoped compiler lock'
        } finally {[IO.File]::WriteAllText($scopePath,$scopeText)}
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
        Assert-CompilerRefusal {Get-Wang} "exact scoped Wang 1.0.11 compiler bytes"
        Copy-VerifiedCompiler $override
        Assert-CompilerPath $override
        Assert-AuthoringCompiler $release $release
        Assert-AuthoringCompiler "$base/missing-explicit" '' 'Invalid WANG_EXE'
        if ((Resolve-EditorCompiler $release) -cne $release) {throw 'Explicit editor path did not win'}
        if ((Resolve-EditorCompiler $override) -cne $override) {throw 'Source editor ignored the explicit compiler'}
        Assert-CompilerRefusal {Resolve-PublishedEditorCompiler $release} 'published Wang'
        Assert-CompilerRefusal {Resolve-PublishedEditorCompiler $override} 'published Wang'
        if($scope.asset.hostSha256){
            $hostFile=Join-Path ([IO.Path]::GetDirectoryName($override)) 'libwang_host.dylib'
            [IO.File]::WriteAllText($hostFile,'wrong host')
            Assert-CompilerRefusal {Get-Wang -WangExe $override} 'host library mismatch'
            Copy-VerifiedCompiler $override
        }
        $env:WANG_EXE="$base/missing"
        Assert-CompilerRefusal {Get-Wang} 'Invalid WANG_EXE'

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

        # A previous full bundle must refuse before the bootstrap process.
        $env:BLACKENGINE_BUNDLE=[IO.Directory]::CreateDirectory("$base/bundle").FullName
        [IO.File]::WriteAllText("$env:BLACKENGINE_BUNDLE/runtime.json",'{}')
        [IO.File]::WriteAllText("$tools/bootstrap.ps1",'throw "Unexpected historical bootstrap execution"')
        $env:WANG_EXE=$override
        $fullRefusal='Full packaging requires exact declared BlackEngine release version|Full runtime or SDK lock has not qualified'
        Assert-CompilerRefusal {Get-Wang} $fullRefusal
        Assert-CompilerRefusal {Resolve-EditorCompiler $release} $fullRefusal

    }
    @{resolver='ok';host=Get-BeHostTriple;demo=$true;editor=$true;authoring=$true;crossSelection=$true;installed='historical-before-bootstrap-refusal';compilerRuns=1} | ConvertTo-Json -Compress
} finally {
    $env:WANG_EXE,$env:WANG_HOME,$env:PATH,$env:BLACKENGINE_BUNDLE,$env:BLACKENGINE_RUNTIME_ROOT,$env:BLACKENGINE_OFFLINE,$env:WANG_LINUX_EXE,$env:HOME=$before
    Close-BeRunCache $lease
}
