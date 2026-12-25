#requires -Version 7.5
<#
.SYNOPSIS
    Verify the engine inside real Kiri containers (Linux x86_64, Windows MinGW+Wine).

.DESCRIPTION
    Kiri (https://github.com/libracoder/kiri) is the container engine used for
    Linux/Windows x86_64 verification (see AGENTS.md and docs/kiri.md).

    Scopes:
      Smoke   - tooling + cgroup preflight + pull + uname smoke container
      Linux   - build ci/kiri/Dockerfile.linux-x86 and run the real engine
                dispatcher `agent` stage inside the Linux x86_64 container
                (repo + Linux wang binary bind-mounted)
      Windows - build ci/kiri/Dockerfile.windows-x86, cross-compile
                scripts/kiri/windows-smoke.wang with MinGW and execute the
                PE32+ x86-64 binary under Wine inside the container
      All     - preflight smoke + Linux + Windows

    -DryRun validates the static Dockerfiles/smoke source/wang binary and
    records the exact planned docker commands without touching a container.
    -AllowBlocked records a host prerequisite gap (for example read-only cgroup2)
    as status=blocked and exits 0; strict default exits 1.

.EXAMPLE
    pwsh -NoProfile -File scripts/verify-kiri.ps1 -Scope All -DockerContext kiri -WangExe ../wang/target/x86_64-unknown-linux-musl/release/wang -OutFile build/ci/kiri-verify.json
#>
param(
    [ValidateSet('Smoke', 'Linux', 'Windows', 'All')]
    [string]$Scope = 'Smoke',
    [string]$Image = 'ubuntu:22.04',
    [string]$DockerContext = '',
    [ValidateSet('auto', 'direct', 'sudo')]
    [string]$DockerMode = 'auto',
    [string]$WangExe = '',
    [string]$RepoDir = '',
    [string]$OutFile = 'build/ci/kiri-verify.json',
    [switch]$DryRun,
    [switch]$AllowBlocked,
    [bool]$UseHostWang = $IsMacOS
)

$ErrorActionPreference = 'Stop'
$root = if ($RepoDir) { (Resolve-Path -LiteralPath $RepoDir).Path } else { (Resolve-Path (Join-Path $PSScriptRoot '..')).Path }
$out = if ([IO.Path]::IsPathRooted($OutFile)) { $OutFile } else { Join-Path $root $OutFile }
$outDir = Split-Path -Parent $out
if ($outDir -and !(Test-Path -LiteralPath $outDir)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }

$checks = [System.Collections.Generic.List[object]]::new()
$blockedReasons = [System.Collections.Generic.List[string]]::new()
$failedReasons = [System.Collections.Generic.List[string]]::new()
$commands = [System.Collections.Generic.List[object]]::new()

function Add-Check([string]$Name, [bool]$Ok, [string]$Detail) {
    $checks.Add([ordered]@{ name = $Name; ok = $Ok; detail = $Detail })
    if (-not $Ok) { $script:failedReasons.Add("${Name}: $Detail") }
}
function Add-Blocked([string]$Name, [string]$Detail) {
    $checks.Add([ordered]@{ name = $Name; ok = $false; blocked = $true; detail = $Detail })
    $script:blockedReasons.Add("${Name}: $Detail")
}
function Add-Planned([string]$Exe, [string[]]$Arguments) {
    $commands.Add([ordered]@{ exe = $Exe; args = @($Arguments) })
}
function Find-Executable([string]$Name) {
    $cmd = Get-Command $Name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) { return $cmd.Source }
    foreach ($dir in @('/opt/homebrew/bin', '/usr/local/bin', (Join-Path $HOME '.local/bin'))) {
        foreach ($file in @($Name, "$Name.exe")) {
            $candidate = Join-Path $dir $file
            if (Test-Path -LiteralPath $candidate -PathType Leaf) { return $candidate }
        }
    }
    return ''
}
function Invoke-Capture([string]$Exe, [string[]]$Arguments, [int]$TimeoutMs = 0) {
    $global:LASTEXITCODE = 0
    if ($TimeoutMs -le 0) {
        $text = (& $Exe @Arguments 2>&1 | Out-String).Trim()
        $code = if ($null -eq $LASTEXITCODE) { 0 } else { $LASTEXITCODE }
        return [pscustomobject]@{ ExitCode = $code; Text = $text }
    }
    $psi = [System.Diagnostics.ProcessStartInfo]::new($Exe)
    foreach ($a in $Arguments) { $psi.ArgumentList.Add($a) }
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.UseShellExecute = $false
    $p = [System.Diagnostics.Process]::Start($psi)
    $stdout = $p.StandardOutput.ReadToEndAsync()
    $stderr = $p.StandardError.ReadToEndAsync()
    if (-not $p.WaitForExit($TimeoutMs)) {
        try { $p.Kill($true) } catch { }
        return [pscustomobject]@{ ExitCode = 124; Text = "timeout after ${TimeoutMs}ms" }
    }
    $p.WaitForExit()
    return [pscustomobject]@{ ExitCode = $p.ExitCode; Text = (($stdout.Result + $stderr.Result).Trim()) }
}

$script:dockerPrefix = @()
$script:ctxArgs = @()
function Invoke-Docker([string[]]$DockerArgs, [int]$TimeoutMs = 0) {
    $all = @($script:dockerPrefix | Select-Object -Skip 1) + $script:ctxArgs + $DockerArgs
    Add-Planned -Exe $script:dockerPrefix[0] -Arguments $all
    return Invoke-Capture -Exe $script:dockerPrefix[0] -Arguments $all -TimeoutMs $TimeoutMs
}

$result = [ordered]@{
    schema = 1
    tool = 'kiri'
    scope = $Scope
    dryRun = [bool]$DryRun
    status = 'failed'
    image = $Image
    host = [ordered]@{
        os = [System.Runtime.InteropServices.RuntimeInformation]::OSDescription
        arch = [string][System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture
        isLinux = $IsLinux
        isWindows = $IsWindows
        isMacOS = $IsMacOS
    }
    versions = [ordered]@{ kiri = ''; docker = '' }
    dockerMode = ''
    wangExe = ''
    checks = @()
    blockedReasons = @()
    failedReasons = @()
    commands = @()
    startedAt = (Get-Date).ToUniversalTime().ToString('o')
    finishedAt = ''
}

# ---- static manifest / image definitions ----
$linuxDockerfile = Join-Path $root 'ci/kiri/Dockerfile.linux-x86'
$winDockerfile = Join-Path $root 'ci/kiri/Dockerfile.windows-x86'
$winSource = Join-Path $root 'scripts/kiri/windows-smoke.wang'
$crossScript = Join-Path $root 'tools/cross-windows.ps1'
$crossSuite = Join-Path $root 'tools/test-cross-windows.ps1'
$linuxCrossScript = Join-Path $root 'tools/cross-linux.ps1'
$linuxCrossSuite = Join-Path $root 'tools/test-cross-linux.ps1'
Add-Check 'dockerfile-linux' (Test-Path -LiteralPath $linuxDockerfile) $linuxDockerfile
Add-Check 'dockerfile-windows' (Test-Path -LiteralPath $winDockerfile) $winDockerfile
Add-Check 'windows-smoke-source' (Test-Path -LiteralPath $winSource) $winSource
Add-Check 'cross-windows-script' (Test-Path -LiteralPath $crossScript) $crossScript
Add-Check 'cross-windows-suite' (Test-Path -LiteralPath $crossSuite) $crossSuite
Add-Check 'cross-linux-script' (Test-Path -LiteralPath $linuxCrossScript) $linuxCrossScript
Add-Check 'cross-linux-suite' (Test-Path -LiteralPath $linuxCrossSuite) $linuxCrossSuite
Add-Check 'gltf-official-package' (Test-Path -LiteralPath (Join-Path $root 'packages/wang-gltf/src/lib.wang')) 'packages/wang-gltf'
Add-Check 'gltf-inspect-tool' (Test-Path -LiteralPath (Join-Path $root 'src/tools/GltfInspect.wang')) 'GltfInspect.wang'
Add-Check 'gltf-inspect-fixtures' (Test-Path -LiteralPath (Join-Path $root 'tools/gltf-fixtures.ps1')) 'gltf-fixtures.ps1'
Add-Check 'gltf-asset-cli' (Test-Path -LiteralPath (Join-Path $root 'tools/gltf-asset.ps1')) 'gltf-asset.ps1'
Add-Check 'gltf-asset-test' (Test-Path -LiteralPath (Join-Path $root 'tools/test-gltf-asset.ps1')) 'test-gltf-asset.ps1'
foreach ($lib in @('wang-lz4','wang-protobuf','wang-crypto','wang-mongo','wang-tiled','wang-obj')) {
    Add-Check "official-$lib" (Test-Path -LiteralPath (Join-Path $root "packages/$lib/src/lib.wang")) "packages/$lib"
}
Add-Check 'lz4-tool' (Test-Path -LiteralPath (Join-Path $root 'src/tools/Lz4Codec.wang')) 'Lz4Codec.wang'
Add-Check 'lz4-fixtures' (Test-Path -LiteralPath (Join-Path $root 'tools/lz4-fixtures.ps1')) 'lz4-fixtures.ps1'
Add-Check 'lz4-tool-test' (Test-Path -LiteralPath (Join-Path $root 'tools/test-lz4-tool.ps1')) 'test-lz4-tool.ps1'
Add-Check 'obj-inspect-tool' (Test-Path -LiteralPath (Join-Path $root 'src/tools/ObjInspect.wang')) 'ObjInspect.wang'
Add-Check 'tiled-inspect-tool' (Test-Path -LiteralPath (Join-Path $root 'src/tools/TiledInspect.wang')) 'TiledInspect.wang'
Add-Check 'text-asset-cli' (Test-Path -LiteralPath (Join-Path $root 'tools/text-asset.ps1')) 'text-asset.ps1'
Add-Check 'text-asset-test' (Test-Path -LiteralPath (Join-Path $root 'tools/test-text-asset.ps1')) 'test-text-asset.ps1'
Add-Check save-codec-tool (Test-Path -LiteralPath (Join-Path $root src/tools/SaveCodec.wang)) SaveCodec.wang
Add-Check save-codec-test (Test-Path -LiteralPath (Join-Path $root tools/test-save-codec.ps1)) test-save-codec.ps1

$wangResolved = ''
if ($Scope -in @('Linux', 'Windows', 'All')) {
    # Both cross targets execute Wang inside Linux. Only use an explicit path.
    if (!$WangExe) { $WangExe = $env:WANG_LINUX_EXE }
    if (!$WangExe) { $WangExe = $env:WANG_EXE }
    $detail = 'Pass -WangExe or set WANG_LINUX_EXE to a Linux x86_64 Release such as ../wang/target/x86_64-unknown-linux-musl/release/wang. For a native host build use pwsh -NoProfile -File ./tools/be.ps1 build.'
    if ($WangExe) {
        $item = Get-Item -LiteralPath $WangExe -ErrorAction SilentlyContinue
        if ($item -is [IO.FileInfo]) {
            $wangResolved = $item.FullName
            $detail = $wangResolved
        } else {
            $detail = "Invalid Linux Wang binary: $WangExe. $detail"
        }
    }
    $result.wangExe = $wangResolved
    if ($UseHostWang -and $Scope -eq 'Windows') {
        Add-Check 'wang-linux-binary' $true 'host-current-compiler mode (Get-Wang resolved by cross-windows.ps1)'
    } else {
        Add-Check 'wang-linux-binary' ([bool]$wangResolved) $detail
    }
}

# Build the planned container commands (used by both -DryRun and real runs).
$plan = [ordered]@{ linux = $null; windows = $null }
if ($wangResolved) {
    $wangDir = Split-Path -Parent $wangResolved
    $wangName = Split-Path -Leaf $wangResolved
    $baseMounts = @(
        '--mount', "type=bind,source=$root,target=/work",
        '--mount', "type=bind,source=$wangDir,target=/opt/wang,readonly"
    )
    $innerLinux = "uname -sm; export WANG_EXE='/opt/wang/$wangName'; export PATH='/opt/wang:/usr/local/bin:/usr/bin:/bin'; pwsh -NoProfile -File ci/blackengine-ci.ps1 run -Stage agent -OutDir build/ci/kiri-linux-x86"
    $linuxRunArgs = @('run', '--rm', '--platform', 'linux/amd64', '-w', '/work') + $baseMounts + @('blackengine-kiri-linux:local', 'sh', '-lc', $innerLinux)
    $plan.linux = [ordered]@{
        dockerfile = 'ci/kiri/Dockerfile.linux-x86'
        context = 'ci/kiri'
        image = 'blackengine-kiri-linux:local'
        build = @('build', '--platform', 'linux/amd64', '--load', '-f', $linuxDockerfile, '-t', 'blackengine-kiri-linux:local', (Join-Path $root 'ci/kiri'))
        run = $linuxRunArgs
        expect = 'Linux x86_64 + agent stage rc=0'
    }
    $innerWin = "set -e; export TARGET_CC=x86_64-w64-mingw32-gcc; export PATH='/opt/wang:/usr/local/bin:/usr/bin:/bin'; mkdir -p build/ci/kiri-windows-x86; /opt/wang/$wangName build-bin scripts/kiri/windows-smoke.wang --target x86_64-pc-windows-msvc --no-plugins -o build/ci/kiri-windows-x86; EXE=`$(find build/ci/kiri-windows-x86 -name '*.exe' | head -1); test -n `"`$EXE`"; file `"`$EXE`"; WINE=`$(command -v wine64-stable || command -v wine64 || command -v wine || echo /usr/lib/wine/wine64); test -x `"`$WINE`"; export WINEDEBUG=-all WINEPREFIX=/tmp/wine WINEARCH=win64; `"`$WINE`" `"`$EXE`""
    $winRunArgs = @('run', '--rm', '--platform', 'linux/amd64', '-w', '/work') + $baseMounts + @('blackengine-kiri-windows:local', 'sh', '-lc', $innerWin)
    $plan.windows = [ordered]@{
        dockerfile = 'ci/kiri/Dockerfile.windows-x86'
        context = 'ci/kiri'
        image = 'blackengine-kiri-windows:local'
        build = @('build', '--platform', 'linux/amd64', '--load', '-f', $winDockerfile, '-t', 'blackengine-kiri-windows:local', (Join-Path $root 'ci/kiri'))
        run = $winRunArgs
        expect = 'PE32+ x86-64 + kiri-wine-ok total = 45'
    }
} else {
    $plan.linux = [ordered]@{ dockerfile = 'ci/kiri/Dockerfile.linux-x86'; context = 'ci/kiri'; image = 'blackengine-kiri-linux:local'; expect = 'Linux x86_64 + agent stage rc=0' }
    $plan.windows = [ordered]@{ dockerfile = 'ci/kiri/Dockerfile.windows-x86'; context = 'ci/kiri'; image = 'blackengine-kiri-windows:local'; expect = 'PE32+ x86-64 + kiri-wine-ok total = 45' }
    if ($UseHostWang) {
        $plan.windows.build = @('build', '--platform', 'linux/amd64', '--load', '-f', $winDockerfile, '-t', 'blackengine-kiri-windows:local', (Join-Path $root 'ci/kiri'))
    }
}

if ($Scope -in @('Windows', 'All')) {
    $crossPlan = @('-NoProfile', '-File', $crossSuite)
    if ($UseHostWang) { $crossPlan += '-UseHostWang' }
    elseif ($wangResolved) { $crossPlan += @('-WangLinux', $wangResolved) }
    $kiriResolved = Find-Executable 'kiri'
    if ($kiriResolved) { $crossPlan += @('-Kiri', $kiriResolved) }
    Add-Planned -Exe 'pwsh' -Arguments $crossPlan
}
if ($Scope -in @('Linux', 'All')) {
    $linuxPlan = @('-NoProfile', '-File', $linuxCrossSuite)
    if ($wangResolved) { $linuxPlan += @('-WangLinux', $wangResolved) }
    $kiriResolved = Find-Executable 'kiri'
    if ($kiriResolved) { $linuxPlan += @('-Kiri', $kiriResolved) }
    Add-Planned -Exe 'pwsh' -Arguments $linuxPlan
}

if ($DryRun -or ($Scope -ne 'Smoke' -and !$wangResolved -and !($UseHostWang -and $Scope -eq 'Windows'))) {
    $result.status = if ($failedReasons.Count -eq 0) { 'passed' } else { 'failed' }
    $result.checks = @($checks)
    $result.failedReasons = @($failedReasons)
    $result.commands = @($commands)
    $result.finishedAt = (Get-Date).ToUniversalTime().ToString('o')
    $json = $result | ConvertTo-Json -Depth 10
    Set-Content -LiteralPath $out -Value $json -Encoding utf8NoBOM
    Write-Host "[kiri] preflight status=$($result.status) scope=$Scope -> $out"
    foreach ($f in $failedReasons) { Write-Host "[kiri] FAILED $f" }
    if ($result.status -eq 'passed') { exit 0 } else { exit 1 }
}

# ---- tooling ----
$kiriExe = Find-Executable 'kiri'
if ($kiriExe) {
    $r = Invoke-Capture -Exe $kiriExe -Arguments @('--version')
    $result.versions.kiri = $r.Text
    Add-Check 'kiri-cli' ($r.ExitCode -eq 0 -and $r.Text -match 'kiri') $r.Text
} else {
    Add-Blocked 'kiri-cli' 'kiri binary not found in PATH or common install directories'
}

$dockerExe = Find-Executable 'docker'
if (-not $dockerExe) {
    Add-Blocked 'docker-cli' 'docker client not found in PATH or common install directories'
} else {
    if ($DockerContext) { $script:ctxArgs = @('--context', $DockerContext) }
    $modes = @(switch ($DockerMode) {
        'direct' { 'direct' }
        'sudo' { 'sudo' }
        default { 'direct', 'sudo' }
    })
    $serverText = ''
    $selected = $false
    foreach ($mode in $modes) {
        $prefix = @(if ($mode -eq 'sudo') { 'sudo', '-n', $dockerExe } else { $dockerExe })
        $all = @($prefix | Select-Object -Skip 1) + $script:ctxArgs + @('version', '--format', '{{.Server.Version}}')
        $r = Invoke-Capture -Exe $prefix[0] -Arguments $all
        $serverText = $r.Text
        if ($r.ExitCode -eq 0) {
            $script:dockerPrefix = $prefix
            $result.dockerMode = $mode
            $selected = $true
            break
        }
    }
    if (-not $selected) {
        Add-Blocked 'docker-daemon' "docker client cannot reach a daemon: $serverText"
    } else {
        $result.versions.docker = $serverText
        Add-Check 'docker-daemon' $true "mode=$($result.dockerMode) server=$serverText"
    }
}

# ---- host prerequisite: writable cgroup2 on Linux host engines ----
$cgroupRo = $false
if ($IsLinux) {
    $cgroupLine = @(Get-Content -LiteralPath '/proc/mounts' -ErrorAction SilentlyContinue | Where-Object {
        $cols = $_ -split '\s+'
        $cols.Count -ge 4 -and $cols[1] -eq '/sys/fs/cgroup' -and $cols[2] -eq 'cgroup2'
    } | Select-Object -First 1)
    if (-not $cgroupLine) {
        $cgroupRo = $true
        Add-Blocked 'cgroup2' 'no cgroup2 mount at /sys/fs/cgroup (Kiri Linux engine needs writable cgroup2)'
    } else {
        $opts = (($cgroupLine -split '\s+')[3] -split ',')
        $cgroupRo = $opts -contains 'ro'
        if ($cgroupRo) {
            Add-Blocked 'cgroup2' "/sys/fs/cgroup mounted read-only ($($opts -join ',')); Kiri Linux engine needs writable cgroup2"
        } else {
            Add-Check 'cgroup2' $true '/sys/fs/cgroup cgroup2 is rw'
        }
    }
} else {
    Add-Check 'cgroup2' $true 'not applicable (macOS/Windows host VM engine)'
}

# ---- runtime smoke + scope verification ----
if ($script:dockerPrefix.Count -gt 0 -and -not $cgroupRo) {
    $pull = Invoke-Docker -DockerArgs @('pull', $Image) -TimeoutMs 180000
    Add-Check 'pull' ($pull.ExitCode -eq 0) $pull.Text
    if ($pull.ExitCode -eq 0) {
        $run = Invoke-Docker -DockerArgs @('run', '--rm', '--platform', 'linux/amd64', $Image, 'uname', '-sm') -TimeoutMs 120000
        $ok = $run.ExitCode -eq 0 -and $run.Text -match 'Linux\s+x86_64'
        if ($ok) {
            Add-Check 'run-linux-amd64' $true $run.Text
        } elseif ($run.Text -match 'Invalid argument \(os error 22\)' -or $run.Text -match 'Read-only file system|No such file or directory \(os error 2\)') {
            Add-Blocked 'run-linux-amd64' "container start failed in this host: $($run.Text)"
        } else {
            Add-Check 'run-linux-amd64' $false $run.Text
        }
    }

    $runLinux = $Scope -in @('Linux', 'All')
    $runWindows = $Scope -in @('Windows', 'All')
    if ($runLinux -and $failedReasons.Count -eq 0 -and $blockedReasons.Count -eq 0) {
        if ($plan.linux -and $plan.linux.build) {
            $b = Invoke-Docker -DockerArgs $plan.linux.build -TimeoutMs 600000
            Add-Check 'linux-image-build' ($b.ExitCode -eq 0) ($b.Text.Substring(0, [Math]::Min(600, $b.Text.Length)))
            if ($b.ExitCode -eq 0) {
                $rr = Invoke-Docker -DockerArgs $plan.linux.run -TimeoutMs 300000
                $outText = $rr.Text
                $ok = $rr.ExitCode -eq 0 -and $outText -match 'Linux\s+x86_64'
                if ($ok) {
                    $reportPath = Join-Path $root 'build/ci/kiri-linux-x86/ci-report-agent.json'
                    if (Test-Path -LiteralPath $reportPath) {
                        try {
                            $rep = Get-Content -LiteralPath $reportPath -Raw | ConvertFrom-Json
                            if ($rep.status -and $rep.status -ne 'succeeded') { $ok = $false }
                        } catch { $ok = $false; $outText = $outText + "`n(report parse failed)" }
                    }
                }
                if ($ok) { Add-Check 'linux-x86-agent-stage' $true ($outText.Substring(0, [Math]::Min(1500, $outText.Length))) }
                elseif ($rr.Text -match 'Invalid argument \(os error 22\)') { Add-Blocked 'linux-x86-agent-stage' "container start failed: $($rr.Text)" }
                else { Add-Check 'linux-x86-agent-stage' $false ($outText.Substring(0, [Math]::Min(1500, $outText.Length))) }

                if ($UseHostWang) {
                    $crossCmd = Join-Path $root 'tools/cross-windows.ps1'
                    $smokeArgs = @('-NoProfile', '-File', $crossCmd, '-Entry', 'scripts/kiri/windows-smoke.wang',
                        '-OutDir', 'build/cross-windows/windows-smoke', '-Run', '-Kiri', $kiriExe, '-UseHostWang')
                    Add-Planned -Exe 'pwsh' -Arguments $smokeArgs
                    $hs = Invoke-Capture -Exe 'pwsh' -Arguments $smokeArgs -TimeoutMs 300000
                    $hsOk = $hs.ExitCode -eq 0 -and $hs.Text -match 'kiri-wine-ok total = 45'
                    Add-Check 'windows-host-wang-wine' $hsOk ($hs.Text.Substring(0, [Math]::Min(1500, $hs.Text.Length)))
                }
                if ($kiriExe -and ($wangResolved -or $UseHostWang)) {
                    $pwshExe = [Environment]::ProcessPath
                    if (-not $pwshExe) { $pwshExe = 'pwsh' }
                    $linuxSuiteArgs = @('-NoProfile', '-File', $linuxCrossSuite, '-Kiri', $kiriExe, '-WangLinux', $wangResolved,
                        '-Image', 'blackengine-kiri-linux:local')
                    Add-Planned -Exe $pwshExe -Arguments $linuxSuiteArgs
                    $lcs = Invoke-Capture -Exe $pwshExe -Arguments $linuxSuiteArgs -TimeoutMs 900000
                    $linuxSuiteText = $lcs.Text.Trim()
                    $linuxSuiteOk = $lcs.ExitCode -eq 0 -and $linuxSuiteText -match '"format":"blackengine\.cross-linux-suite/1"' -and $linuxSuiteText -match '"ok":true'
                    if ($linuxSuiteOk) { Add-Check 'linux-x86-cross-suite' $true ($linuxSuiteText.Substring(0, [Math]::Min(1500, $linuxSuiteText.Length))) }
                    elseif ($linuxSuiteText -match 'Invalid argument \(os error 22\)') { Add-Blocked 'linux-x86-cross-suite' "container start failed: $linuxSuiteText" }
                    else { Add-Check 'linux-x86-cross-suite' $false ($linuxSuiteText.Substring(0, [Math]::Min(1500, $linuxSuiteText.Length))) }
                } else {
                    Add-Blocked 'linux-x86-cross-suite' 'kiri CLI or Linux wang binary unavailable for cross suite'
                }
            }
        } else {
            Add-Check 'linux-x86-agent-stage' $false 'Linux container plan unavailable (missing Wang binary)'
        }
    }
    if ($runWindows -and $failedReasons.Count -eq 0 -and $blockedReasons.Count -eq 0) {
        if ($plan.windows -and $plan.windows.build) {
            $b = Invoke-Docker -DockerArgs $plan.windows.build -TimeoutMs 900000
            Add-Check 'windows-image-build' ($b.ExitCode -eq 0) ($b.Text.Substring(0, [Math]::Min(600, $b.Text.Length)))
            if ($b.ExitCode -eq 0) {
                if ($UseHostWang) {
                    $crossCmd = Join-Path $root 'tools/cross-windows.ps1'
                    $smokeArgs = @('-NoProfile', '-File', $crossCmd, '-Entry', 'scripts/kiri/windows-smoke.wang',
                        '-OutDir', 'build/cross-windows/windows-smoke', '-Run', '-Kiri', $kiriExe, '-UseHostWang')
                    Add-Planned -Exe 'pwsh' -Arguments $smokeArgs
                    $hs = Invoke-Capture -Exe 'pwsh' -Arguments $smokeArgs -TimeoutMs 300000
                    $pe = Join-Path $root 'build/cross-windows/windows-smoke/blackengine.exe'
                    $peText = if (Test-Path -LiteralPath $pe) { (& file $pe) -join ' ' } else { '' }
                    $hsOk = $hs.ExitCode -eq 0 -and $hs.Text -match 'kiri-wine-ok total = 45' -and $peText -match 'PE32\+ executable'
                    Add-Check 'windows-x86-mingw-wine' $hsOk ($peText + "`n" + $hs.Text.Substring(0, [Math]::Min(1200, $hs.Text.Length)))
                } else {
                    $rr = Invoke-Docker -DockerArgs $plan.windows.run -TimeoutMs 300000
                    $outText = $rr.Text
                    $ok = $rr.ExitCode -eq 0 -and $outText -match 'PE32\+ executable' -and $outText -match 'kiri-wine-ok total = 45'
                    if ($ok) { Add-Check 'windows-x86-mingw-wine' $true ($outText.Substring(0, [Math]::Min(1500, $outText.Length))) }
                    elseif ($rr.Text -match 'Invalid argument \(os error 22\)') { Add-Blocked 'windows-x86-mingw-wine' "container start failed: $($rr.Text)" }
                    else { Add-Check 'windows-x86-mingw-wine' $false ($outText.Substring(0, [Math]::Min(1500, $outText.Length))) }
                }

                if ($kiriExe -and ($wangResolved -or $UseHostWang)) {
                    $pwshExe = [Environment]::ProcessPath
                    if (-not $pwshExe) { $pwshExe = 'pwsh' }
                    $suiteArgs = @('-NoProfile', '-File', $crossSuite, '-Kiri', $kiriExe,
                        '-Image', 'blackengine-kiri-windows:local')
                    if ($UseHostWang) { $suiteArgs += '-UseHostWang' }
                    else { $suiteArgs += @('-WangLinux', $wangResolved) }
                    Add-Planned -Exe $pwshExe -Arguments $suiteArgs
                    $cs = Invoke-Capture -Exe $pwshExe -Arguments $suiteArgs -TimeoutMs 900000
                    $suiteText = $cs.Text.Trim()
                    $suiteOk = $cs.ExitCode -eq 0 -and $suiteText -match '"format":"blackengine\.cross-windows-suite/1"' -and $suiteText -match '"ok":true'
                    if ($suiteOk) { Add-Check 'windows-x86-cross-suite' $true ($suiteText.Substring(0, [Math]::Min(1500, $suiteText.Length))) }
                    elseif ($suiteText -match 'Invalid argument \(os error 22\)') { Add-Blocked 'windows-x86-cross-suite' "container start failed: $suiteText" }
                    else { Add-Check 'windows-x86-cross-suite' $false ($suiteText.Substring(0, [Math]::Min(1500, $suiteText.Length))) }
                } else {
                    Add-Blocked 'windows-x86-cross-suite' 'kiri CLI or Linux wang binary unavailable for cross suite'
                }
            }
        } else {
            Add-Check 'windows-x86-mingw-wine' $false 'Windows container plan unavailable (missing Wang binary)'
        }
    }
} else {
    Add-Blocked 'runtime-skipped' 'container verification not attempted: prerequisites missing/blocked'
}

$result.checks = @($checks)
$result.blockedReasons = @($blockedReasons)
$result.failedReasons = @($failedReasons)
$result.commands = @($commands)
if ($blockedReasons.Count -gt 0 -and $failedReasons.Count -eq 0) {
    $result.status = 'blocked'
} elseif ($failedReasons.Count -gt 0) {
    $result.status = 'failed'
} else {
    $result.status = 'passed'
}
$result.finishedAt = (Get-Date).ToUniversalTime().ToString('o')
$json = $result | ConvertTo-Json -Depth 10
Set-Content -LiteralPath $out -Value $json -Encoding utf8NoBOM
Write-Host "[kiri] status=$($result.status) scope=$Scope mode=$($result.dockerMode) -> $out"
foreach ($b in $blockedReasons) { Write-Host "[kiri] BLOCKED $b" }
foreach ($f in $failedReasons) { Write-Host "[kiri] FAILED $f" }
if ($result.status -eq 'passed') { exit 0 }
if ($result.status -eq 'blocked' -and $AllowBlocked) { exit 0 }
exit 1
