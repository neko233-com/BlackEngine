# BlackEngine gates run only the engine tests, never independent demo projects.
# Use -RequireNativeCoverage for strict AOT parity and -VerifyDemoShots for
# the external demo captures in addition to the three live engine frames.
param(
    [ValidateRange(1, 8)][int]$Jobs = 4,
    [switch]$SkipNative,
    [switch]$NativeOnly,
    [ValidateRange(1, 86400)][int]$TimeoutSeconds = 3200,
    [switch]$RequireNativeCoverage,
    [switch]$VerifyDemoShots,
    [switch]$IncludeHostOnly,
    [string[]]$TestFile
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
. "$PSScriptRoot/guard.ps1"

function Get-BeHostOnlyPlatform([string]$Path) {
    foreach ($line in Get-Content -LiteralPath $Path -TotalCount 8) {
        if ($line -match '^\s*//\s*host-only:\s*([A-Za-z]+)') { return $Matches[1].ToLowerInvariant() }
    }
    return ''
}
function Test-BeHostOnlySkip([string]$platform) {
    if (!$platform) { return $false }
    switch ($platform) {
        'windows' { return !$IsWindows }
        'linux' { return !$IsLinux }
        'macos' { return !$IsMacOS }
        default { return $false }
    }
}
$hostPlatform = if ($IsWindows) { 'Windows' } elseif ($IsLinux) { 'Linux' } elseif ($IsMacOS) { 'macOS' } else { 'unknown' }
if ($NativeOnly -and $VerifyDemoShots) { throw 'Demo verification requires both suites' }
if ($SkipNative -and ($RequireNativeCoverage -or $VerifyDemoShots -or $NativeOnly)) {
    throw 'Native coverage and external demo rendering require the native toolchain'
}
$timer=[Diagnostics.Stopwatch]::StartNew()
$cases=[ordered]@{}
$selected = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
if ($PSBoundParameters.ContainsKey('TestFile')) {
    if (!$TestFile.Count -or $VerifyDemoShots) { throw 'Select test files without demo verification' }
    if ($TestFile.Count -gt 16) { throw 'Select up to 16 related engine test files per run' }
    foreach ($entry in $TestFile) {
        $name,$filter=$entry.Split(':',2)
        if ($entry.Contains(':') -and ($filter -cnotmatch '^[A-Za-z_][A-Za-z0-9_]{0,127}\z' -or $NativeOnly -or $SkipNative)) {
            throw 'Use a nonempty function substring with both backends'
        }
        if ($name -cmatch '^[A-Za-z_][A-Za-z0-9_-]*\z') {
            $selectorKey=($name.ToLowerInvariant() -replace '[-_]','')
            $candidates=@(Get-ChildItem -LiteralPath (Join-Path $root 'tests') -Filter '*.test.wang' -File -Recurse |
                Where-Object { (($_.Name -replace '\.test\.wang$','').ToLowerInvariant() -replace '[-_]','') -ceq $selectorKey })
            if ($candidates.Count -gt 1) { throw "Ambiguous test selector: $name" }
            if ($candidates.Count -eq 1) {
                $name='tests/'+[IO.Path]::GetRelativePath((Join-Path $root 'tests'),$candidates[0].FullName).Replace('\','/')
            } else { $name="tests/$name.test.wang" }
        }
        $file = ($name -replace '\\','/') -replace '^\./',''
        if ($file -cnotmatch '\Atests/(?:[\w-]+/)*[\w.-]+\.test\.wang\z' -or
            !(Test-Path -LiteralPath (Join-Path $root $file) -PathType Leaf)) {
            throw "Expected an existing tests/*.test.wang file: $name"
        }
        $hostOnly = Get-BeHostOnlyPlatform (Join-Path $root $file)
        if ((Test-BeHostOnlySkip $hostOnly) -and !$IncludeHostOnly) {
            throw "Host-only test ($hostOnly) cannot run on ${hostPlatform}: $file (use -IncludeHostOnly to force)"
        }
        $key=$file.Substring(6)
        if (!$selected.Add($key)) { throw "Duplicate test file: $key" }
        $cases[$key]=$filter
    }
    . "$PSScriptRoot/test-focused.ps1"
}
$wang = Get-Wang

# Wang uses <project>/.wang-tmp even if TEMP is set. Keep local clone
# fixtures, generated scene files and test executables inside one lease.
$run = New-BeRunCache
$originalPath = $env:PATH
$originalCompiler = $env:WANG_EXE
$originalGitConfig = $env:GIT_CONFIG_GLOBAL
$entered = $false
try {
    # Keep explicit relative overrides valid inside the isolated project.
    $env:WANG_EXE = $wang
    # git-next currently creates a partial clone on --depth 1 --branch.
    # Package tests require full Git for Windows, scoped to these child processes.
    $gitExe = if ($IsWindows) {
        Get-Command git.exe -All -ErrorAction SilentlyContinue | Where-Object { $_.FileVersionInfo.ProductName -eq 'Git' -or $_.FileVersionInfo.FileDescription -eq 'Git for Windows' } | Select-Object -First 1
    } else { $null }
    if ($gitExe) {
        $gitDir=Split-Path $gitExe.Source
        # Prefer the actual binary over the cmd launcher. The package test
        # runner treats even a transient descendant at process exit as a leak.
        foreach ($arch in 'ucrt64','mingw64') {
            $direct=Join-Path $gitDir "../$arch/bin/git.exe"
            if ([IO.File]::Exists($direct)) {
                $gitDir=(Get-Item -LiteralPath $direct).Directory.FullName
                break
            }
        }
        $env:PATH = $gitDir + ';' + $originalPath
    }
    # No user hooks, filesystem monitor or detached Git maintenance for local
    # clone fixtures. Leave the user's own Git configuration untouched.
    $env:GIT_CONFIG_GLOBAL=Join-Path $run.FullName 'gitconfig'
    @('[init]','defaultBranch = main','[gc]','auto = 0','[maintenance]','auto = false','[core]','fsmonitor = false') |
        Set-Content -LiteralPath $env:GIT_CONFIG_GLOBAL -Encoding ascii
    $suiteDir = New-Item -ItemType Directory -Path (Join-Path $run.FullName 'build-suite')
    foreach ($item in 'wang.toml','README.md') {
        [IO.File]::Copy((Join-Path $root $item),(Join-Path $suiteDir.FullName $item))
    }
    if ($selected.Count) {
        . "$PSScriptRoot/test-impact.ps1"
        Copy-BeFocusedInputs $root $suiteDir.FullName @($selected)
    } else {
        foreach ($item in 'src','tests') {
            Copy-Item -LiteralPath (Join-Path $root $item) -Destination $suiteDir.FullName -Recurse
        }
        # Engine tests import external packages (wanglib/2, wang-aseprite, ...):
        # copy the whole packages tree into the isolated suite.
        if (Test-Path -LiteralPath (Join-Path $root 'packages')) {
            Copy-Item -LiteralPath (Join-Path $root 'packages') -Destination $suiteDir.FullName -Recurse
        }
    }
    # Host-only files stay in the repository for real Windows hosts, but are
    # excluded from this host's isolated suite so a green run is not masked.
    $hostOnlySkipped = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    if (!$IncludeHostOnly) {
        $suiteTests = Join-Path $suiteDir.FullName 'tests'
        $opts = [IO.EnumerationOptions]::new()
        $opts.RecurseSubdirectories = $true
        $opts.AttributesToSkip = [IO.FileAttributes]::ReparsePoint
        foreach ($file in [IO.Directory]::EnumerateFiles($suiteTests, '*.test.wang', $opts)) {
            $platform = Get-BeHostOnlyPlatform $file
            if (Test-BeHostOnlySkip $platform) {
                [void]$hostOnlySkipped.Add([IO.Path]::GetRelativePath($suiteTests, $file).Replace('\','/'))
                [IO.File]::Delete($file)
            }
        }
        if ($hostOnlySkipped.Count) {
            Write-Warning "Skipping $($hostOnlySkipped.Count) host-only test file(s) on ${hostPlatform}: $(($hostOnlySkipped | Sort-Object) -join ', ')"
        }
    }
    if ($selected.Count -and !$IncludeHostOnly) {
        foreach ($skipped in $hostOnlySkipped) {
            if ($selected.Contains($skipped)) { throw "Host-only test excluded on ${hostPlatform}: $skipped" }
        }
    }
    if (!$selected.Count -or $selected.Contains('SceneFormat.test.wang')) {
        . "$PSScriptRoot/scene-fixtures.ps1"
        Initialize-BeSceneFixtures $suiteDir.FullName
    }
    Push-Location $suiteDir.FullName
    $entered = $true
    $failed = 0
    $unsupported = 0
    $testRoot = (Get-Item -LiteralPath 'tests').FullName
    $pending = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($file in Get-ChildItem -LiteralPath $testRoot -Recurse -File -Filter '*.test.wang') {
        [void]$pending.Add([IO.Path]::GetRelativePath($testRoot, $file.FullName).Replace('\','/'))
    }
    if ($selected.Count -and !$selected.SetEquals($pending)) { throw 'Selected tests do not match the isolated suite' }
    $expectedCount = $pending.Count
    if (!$expectedCount) { throw 'No engine tests found' }

    if ($selected.Count -and !$SkipNative -and !$NativeOnly) {
        Invoke-BeFocusedSuite $wang $cases $Jobs $TimeoutSeconds $timer
        return
    }
    foreach ($suite in 'interpreter', 'native') {
        if ($NativeOnly -and $suite -eq 'interpreter') { continue }
        $arguments = @('test', 'tests', '-j', "$Jobs")
        if ($suite -eq 'native') {
            if ($SkipNative) { break }
            $arguments += '--native'
            $nativeCache = Join-Path $root 'build/native-test-cache'
            [void][IO.Directory]::CreateDirectory($nativeCache)
            $nativeHelp = & $wang test --help 2>&1 | Out-String
            if ($nativeHelp -match '--native-cache-dir') {
                $arguments += @('--native-cache-dir', $nativeCache)
            }
        }
        "== $suite suite =="
        try {
            # Require a complete summary as well as exit code zero. An empty
            # discovery result or truncated stream must never look like success.
            $complete = $false
            Invoke-BeProcess -FilePath $wang -ArgumentList $arguments -TimeoutSeconds $TimeoutSeconds |
                ForEach-Object {
                    "  $_"
                    if ($suite -eq 'interpreter') {
                        if ($_ -match '^== (.+\.test\.wang) ==$') {
                            [void]$pending.Remove(($Matches[1].Replace('\','/') -replace '^tests/',''))
                        }
                        if ($_ -match '^result: ([1-9]\d*) passed, (\d+) skipped, 0 failed, (\d+) total$') {
                            $complete = ([int]$Matches[1] + [int]$Matches[2]) -eq [int]$Matches[3]
                        }
                    } elseif ($_ -match '^native: [1-9]\d* passed, 0 failed, (\d+) unsupported, (\d+) file\(s\)$') {
                        $unsupported = [int]$Matches[1]
                        $complete = [int]$Matches[2] -eq $expectedCount
                    }
                }
            if (!$complete) { throw "Missing or incomplete $suite result for $expectedCount engine test files" }
            if ($suite -eq 'interpreter') {
                if ($pending.Count) { throw "Unexecuted test files: $($pending -join ', ')" }
                # Independently compare new renderer outputs with known frames.
                foreach ($shot in 'engine-frame','urp-full','urp-minimum') {
                    $owner = if ($shot -eq 'engine-frame') { 'EngineFrame.test.wang' } else { 'UrpPipeline.test.wang' }
                    if ($hostOnlySkipped.Contains($owner)) { continue }
                    if ($selected.Count -and !$selected.Contains($owner)) { continue }
                    $expected = Get-FileHash -LiteralPath "tests/fixtures/visual/$shot.png"
                    $rendered = Get-FileHash -LiteralPath "build/shots/$shot.png"
                    if ($expected.Hash -ne $rendered.Hash) { throw "Renderer changed: $shot" }
                    "  $shot.png matches reference"
                }
            } elseif ($unsupported) {
                $message = "$unsupported file(s) unsupported; native coverage incomplete"
                if ($RequireNativeCoverage) { throw $message }
                Write-Warning $message
            }
        } catch {
            Write-Warning "$suite suite failed: $_"
            $failed += 1
        }
    }

    if ($VerifyDemoShots) {
        # Run this after both suites so missing demo toolchain capabilities
        # cannot prevent the engine tests from reporting their own results.
        & "$PSScriptRoot/prepare-shots.ps1" -ProjectRoot $suiteDir.FullName -TimeoutSeconds $TimeoutSeconds
        Invoke-BeProcess $wang @('run','src/tools/VerifyShots.wang') $TimeoutSeconds
    }
    if ($failed -ne 0) { throw "$failed gate(s) failed" }
    if ($SkipNative) { "interpreter passed, native not requested" }
    elseif ($NativeOnly) { "native suite complete, $unsupported unsupported, interpreter not requested" }
    elseif ($unsupported) { "supported tests passed, $unsupported native files unsupported" }
    elseif ($selected.Count) { "selected tests passed ($expectedCount files)" }
    else { "all gates green" }
}
finally {
    if ($entered) { Pop-Location }
    $env:PATH = $originalPath
    $env:WANG_EXE = $originalCompiler
    $env:GIT_CONFIG_GLOBAL = $originalGitConfig
    Close-BeRunCache $run
}
