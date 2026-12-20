#requires -Version 7.5
<#
.SYNOPSIS
    Probe the local Kiri container runtime and run a smoke container.

.DESCRIPTION
    Kiri (https://github.com/libracoder/kiri) is the container engine used for
    Linux/Windows x86_64 verification (see AGENTS.md). This script is the
    opt-in BuildWorld/CI `kiri` stage: it never runs in the default `gate`.

    It records a JSON report with four kinds of facts:
      - tooling: kiri/docker binaries and versions;
      - host: cgroup2 mount and kernel facts that Kiri needs on Linux;
      - runtime: image pull + `docker run --rm --platform linux/amd64 IMAGE uname -sm`;
      - outcome: passed / blocked / failed.

    `blocked` means the host is known not to provide a prerequisite Kiri needs
    (for example a read-only cgroup2 mount inside a sandbox VM). By default a
    blocked probe exits 1 so CI cannot silently claim container verification;
    pass -AllowBlocked to record the environment gap and exit 0.

.EXAMPLE
    pwsh -NoProfile -File scripts/verify-kiri.ps1 -OutFile build/ci/kiri-verify.json
.EXAMPLE
    pwsh -NoProfile -File scripts/verify-kiri.ps1 -AllowBlocked -OutFile build/ci/kiri-verify.json
#>
param(
    [string]$Image = 'ubuntu:22.04',
    [string]$DockerContext = '',
    [ValidateSet('auto', 'direct', 'sudo')]
    [string]$DockerMode = 'auto',
    [switch]$AllowBlocked,
    [string]$OutFile = 'build/ci/kiri-verify.json'
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$out = if ([IO.Path]::IsPathRooted($OutFile)) { $OutFile } else { Join-Path $root $OutFile }
$outDir = Split-Path -Parent $out
if ($outDir -and !(Test-Path -LiteralPath $outDir)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }

$checks = [System.Collections.Generic.List[object]]::new()
$blockedReasons = [System.Collections.Generic.List[string]]::new()
$failedReasons = [System.Collections.Generic.List[string]]::new()

function Add-Check([string]$Name, [bool]$Ok, [string]$Detail) {
    $checks.Add([ordered]@{ name = $Name; ok = $Ok; detail = $Detail })
    if (-not $Ok) { $script:failedReasons.Add("${Name}: $Detail") }
}
function Add-Blocked([string]$Name, [string]$Detail) {
    $checks.Add([ordered]@{ name = $Name; ok = $false; blocked = $true; detail = $Detail })
    $script:blockedReasons.Add("${Name}: $Detail")
}
function Invoke-Capture([string]$Exe, [string[]]$Arguments) {
    $global:LASTEXITCODE = 0
    $text = (& $Exe @Arguments 2>&1 | Out-String).Trim()
    $code = if ($null -eq $LASTEXITCODE) { 0 } else { $LASTEXITCODE }
    return [pscustomobject]@{ ExitCode = $code; Text = $text }
}

$result = [ordered]@{
    schema = 1
    tool = 'kiri'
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
    checks = @()
    blockedReasons = @()
    failedReasons = @()
    startedAt = (Get-Date).ToUniversalTime().ToString('o')
    finishedAt = ''
}

# ---- tooling ----
$kiriCmd = Get-Command kiri -ErrorAction SilentlyContinue
if ($kiriCmd) {
    $r = Invoke-Capture $kiriCmd.Path @('--version')
    $result.versions.kiri = $r.Text
    Add-Check 'kiri-cli' ($r.ExitCode -eq 0 -and $r.Text -match 'kiri') $r.Text
} else {
    Add-Check 'kiri-cli' $false 'kiri binary not found in PATH'
}

$dockerCmd = Get-Command docker -ErrorAction SilentlyContinue
$dockerExe = if ($dockerCmd) { $dockerCmd.Path } else { '' }
$dockerPrefix = @()
if (-not $dockerExe) {
    Add-Check 'docker-cli' $false 'docker client not found in PATH'
} else {
    $ctxArgs = @()
    if ($DockerContext) { $ctxArgs = @('--context', $DockerContext) }
    $modes = @(switch ($DockerMode) {
        'direct' { 'direct' }
        'sudo' { 'sudo' }
        default { 'direct', 'sudo' }
    })
    $serverText = ''
    foreach ($mode in $modes) {
        $prefix = @(if ($mode -eq 'sudo') { 'sudo', '-n', $dockerExe } else { $dockerExe })
        $r = Invoke-Capture -Exe $prefix[0] -Arguments (@($prefix | Select-Object -Skip 1) + $ctxArgs + @('version', '--format', '{{.Server.Version}}'))
        if ($r.ExitCode -eq 0) {
            $dockerPrefix = $prefix
            $result.dockerMode = $mode
            $serverText = $r.Text
            break
        }
        $serverText = $r.Text
    }
    if ($dockerPrefix.Count -eq 0) {
        Add-Blocked 'docker-daemon' "docker client cannot reach a daemon: $serverText"
    } else {
        $result.versions.docker = $serverText
        Add-Check 'docker-daemon' $true "mode=$($result.dockerMode) server=$serverText"
    }
}

# ---- host prerequisite: writable cgroup2 (Linux host engine) ----
$cgroupLine = ''
if ($IsLinux) {
    $cgroupLine = @(Get-Content -LiteralPath '/proc/mounts' -ErrorAction SilentlyContinue | Where-Object {
        $cols = $_ -split '\s+'
        $cols.Count -ge 4 -and $cols[1] -eq '/sys/fs/cgroup' -and $cols[2] -eq 'cgroup2'
    } | Select-Object -First 1)
} else {
    $cgroupLine = 'not-linux'
}
$cgroupRo = $false
if ($IsLinux) {
    if (-not $cgroupLine) {
        $cgroupRo = $true
        Add-Blocked 'cgroup2' 'no cgroup2 mount at /sys/fs/cgroup (Kiri on Linux needs writable cgroup2)'
    } else {
        $opts = (($cgroupLine -split '\s+')[3] -split ',')
        $cgroupRo = $opts -contains 'ro'
        if ($cgroupRo) {
            Add-Blocked 'cgroup2' "/sys/fs/cgroup mounted read-only ($($opts -join ',')); Kiri Linux engine needs writable cgroup2 (container start fails ENOENT at cgroup open)"
        } else {
            Add-Check 'cgroup2' $true '/sys/fs/cgroup cgroup2 is rw'
        }
    }
} else {
    Add-Check 'cgroup2' $true 'not applicable outside Linux host engine'
}

# ---- runtime smoke (only when prerequisites look usable) ----
if ($dockerPrefix.Count -gt 0 -and -not $cgroupRo) {
    $ctxArgs = @()
    if ($DockerContext) { $ctxArgs = @('--context', $DockerContext) }
    $pull = Invoke-Capture -Exe $dockerPrefix[0] -Arguments (@($dockerPrefix | Select-Object -Skip 1) + $ctxArgs + @('pull', $Image))
    Add-Check 'pull' ($pull.ExitCode -eq 0) $pull.Text
    if ($pull.ExitCode -eq 0) {
        $run = Invoke-Capture -Exe $dockerPrefix[0] -Arguments (@($dockerPrefix | Select-Object -Skip 1) + $ctxArgs + @('run', '--rm', '--platform', 'linux/amd64', $Image, 'uname', '-sm'))
        $ok = $run.ExitCode -eq 0 -and $run.Text -match 'Linux\s+x86_64'
        if ($ok) {
            Add-Check 'run-linux-amd64' $true $run.Text
        } elseif ($run.Text -match 'Invalid argument \(os error 22\)' -or $run.Text -match 'Read-only file system|No such file or directory \(os error 2\)') {
            Add-Blocked 'run-linux-amd64' "container start failed in this sandbox: $($run.Text)"
        } else {
            Add-Check 'run-linux-amd64' $false $run.Text
        }
    }
} else {
    Add-Blocked 'runtime-skipped' 'container smoke not attempted: prerequisites missing/blocked'
}

$result.checks = @($checks)
$result.blockedReasons = @($blockedReasons)
$result.failedReasons = @($failedReasons)
if ($blockedReasons.Count -gt 0 -and $failedReasons.Count -eq 0) {
    $result.status = 'blocked'
} elseif ($failedReasons.Count -gt 0) {
    $result.status = 'failed'
} else {
    $result.status = 'passed'
}
$result.finishedAt = (Get-Date).ToUniversalTime().ToString('o')
$json = $result | ConvertTo-Json -Depth 8
Set-Content -LiteralPath $out -Value $json -Encoding utf8NoBOM
Write-Host "[kiri] status=$($result.status) mode=$($result.dockerMode) -> $out"
foreach ($b in $blockedReasons) { Write-Host "[kiri] BLOCKED $b" }
foreach ($f in $failedReasons) { Write-Host "[kiri] FAILED $f" }
if ($result.status -eq 'passed') { exit 0 }
if ($result.status -eq 'blocked' -and $AllowBlocked) { exit 0 }
exit 1