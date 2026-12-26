#requires -Version 7.5
<#
.SYNOPSIS
    BlackEngine CI/CD dispatcher. One entry point for BuildWorld pipelines and local runs.

.DESCRIPTION
    Every platform pipeline (ci/buildworld/pipelines/*.pipeline.ts) calls
    `ci/blackengine-ci.ps1 run -Stage <stage>` instead of duplicating commands inside
    the pipeline DSL. `-DryRun` prints the resolved steps without touching the workspace,
    so a BuildWorld pipeline change can be reviewed locally with `plan` or `run -DryRun`.

    Stages:
      check       environment report (tools/be.ps1 status)
      test        scripts/test.ps1 (-Jobs, optional -RequireNativeCoverage)
      agent       scripts/test-agent.ps1 (engine CLI tool surface: tools/call/batch/pack)
      kiri        scripts/verify-kiri.ps1 -Scope All (real Kiri Linux x86 agent stage + Windows x86 MinGW+Wine; not in gate)
      visual      tools/be.ps1 verify-shots (src/tools/VerifyShots.wang)
      render      tools/be.ps1 render demo
      pack        scripts/pack.ps1 (developer ZIP + SHA256SUMS; Windows x64 host only)
      pack-release scripts/pack-release.ps1 (public Windows ZIP + MSI + combined SHA256SUMS)
      windows     tools/player.ps1 windows (MSI + source zip)
      android     tools/player.ps1 android (APK; -AppBundle adds AAB)
      ios         tools/player.ps1 ios (Xcode source package, macOS host)
      web         tools/player.ps1 web (dist/web/index.html)
      minigame    tools/mini-game.ps1 -Platform wechat|douyin
      hot         tools/verify-hot-update.ps1 (local signed update loop)
      shader-lint  tools/shader2d.ps1 -Action lint (offline contract lint, no GPU)
      shader-probe tools/shader2d.ps1 -Action probe (live GLSL compile/link diagnostics)
      shader-verify tools/shader2d.ps1 -Action verify (full 10 VM + 10 native + pixel suite)
      gate        check + test + agent + shader-lint + visual (cross-platform, no pack)
      all         check + test + visual + pack (Windows host pack gate)
      smoke       dispatcher self check (used by ci/test-ci.ps1)
      windows-release / android-release / ios-release / web-release / pack-release:
                  release umbrella stages: platform stage + pack + manifest

.EXAMPLE
    pwsh -NoProfile -File ci/blackengine-ci.ps1 plan -Platform windows -Stage all
    pwsh -NoProfile -File ci/blackengine-ci.ps1 run -Stage test -Jobs 6
#>
param(
    [Parameter(Position = 0)]
    [ValidateSet('run', 'plan', 'doctor', 'self-test')]
    [string]$Command = 'plan',
    [string]$Stage = 'check',
    [ValidateSet('local', 'dev', 'staging', 'prod')]
    [string]$Env = 'local',
    [string]$Platform = 'auto',
    [string]$Project = '',
    [string]$OutDir = 'build/ci',
    [ValidateRange(1, 64)]
    [int]$Jobs = 4,
    [string]$Version = '',
    [string]$UpdateUrl = '',
    [string]$PublicKey = '',
    [string]$ReportPath = '',
    [ValidateSet('wechat', 'douyin')]
    [string]$MiniGamePlatform = 'wechat',
    [switch]$AppBundle,
    [switch]$RequireNativeCoverage,
    [switch]$RequireGpu,
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
. (Join-Path $Root 'scripts/platform.ps1')
$HostPlatform = Get-BeHostPlatform
$Platform = Resolve-BePlatform $Platform
$Pwsh = if ([Environment]::ProcessPath) { [Environment]::ProcessPath } else { (Get-Process -Id $PID).Path }

function Quote-Arg([string]$Value) {
    if ($Value -match '[\s"'']') { return '"' + ($Value -replace '"', '\"') + '"' }
    return $Value
}

function Format-Command([string]$Tool, [string[]]$Arguments) {
    $parts = @($Tool) + @($Arguments | Where-Object { $_ -ne $null -and $_ -ne '' })
    return (($parts | ForEach-Object { Quote-Arg ([string]$_) }) -join ' ')
}

function Get-GitInfo {
    $info = [ordered]@{ commit = ''; branch = ''; dirty = $null }
    try {
        $info.commit = (& git -C $Root rev-parse HEAD 2>$null | Select-Object -First 1)
        $info.branch = (& git -C $Root rev-parse --abbrev-ref HEAD 2>$null | Select-Object -First 1)
        $status = @(& git -C $Root status --porcelain 2>$null)
        $info.dirty = ($status.Count -gt 0)
    } catch { }
    return $info
}

function New-Step([string]$Name, [string]$Tool, [string[]]$Arguments) {
    return [pscustomobject]@{
        Name = $Name
        Tool = $Tool
        Arguments = @($Arguments | Where-Object { $_ -ne $null -and $_ -ne '' })
    }
}

function Get-StageSteps([string]$Name) {
    $artifactBase = $OutDir.TrimEnd('/', '\')
    $playerCommon = @()
    if ($Project) { $playerCommon += @('-Project', $Project) }
    if ($UpdateUrl) { $playerCommon += @('-UpdateUrl', $UpdateUrl) }
    if ($PublicKey) { $playerCommon += @('-PublicKey', $PublicKey) }
    switch ($Name.ToLowerInvariant()) {
        'check' { return @(New-Step 'environment' 'tools/be.ps1' @('status')) }
        'test' {
            $a = @('-Jobs', "$Jobs")
            if ($RequireNativeCoverage) { $a += '-RequireNativeCoverage' }
            return @(New-Step 'tests' 'scripts/test.ps1' $a)
        }
        'agent' {
            return @(New-Step 'agent-cli' 'scripts/test-agent.ps1' @())
        }
        'kiri' {
            return @(New-Step 'kiri-verify' 'scripts/verify-kiri.ps1' @('-Scope', 'All', '-OutFile', "$artifactBase/kiri-verify.json"))
        }
        'visual' {
            return @(New-Step 'verify-shots' 'tools/be.ps1' @('verify-shots'))
        }
        'render' { return @(New-Step 'render-demo' 'tools/be.ps1' @('render', 'demo')) }
        'pack' {
            $a = @()
            if ($Version) { $a += @('-Version', $Version) }
            return @(New-Step 'pack-engine' 'scripts/pack.ps1' $a)
        }
        'pack-release' {
            $a = @('-OutDir', (Join-Path $artifactBase "artifacts/release-$([guid]::NewGuid().ToString('N'))"))
            if ($Version) { $a += @('-Version', $Version) }
            return @(New-Step 'pack-engine-release' 'scripts/pack-release.ps1' $a)
        }
        'windows' {
            $a = @('windows', '-OutDir', "$artifactBase/artifacts/windows") + $playerCommon
            if ($env:BE_VERIFY_INSTALL -eq '1') { $a += '-VerifyInstall' }
            return @(New-Step 'player-windows' 'tools/player.ps1' $a)
        }
        'android' {
            $a = @('android', '-OutDir', "$artifactBase/artifacts/android") + $playerCommon
            if ($env:BE_KEYSTORE) { $a += @('-Keystore', $env:BE_KEYSTORE) }
            if ($env:BE_KEY_ALIAS) { $a += @('-KeyAlias', $env:BE_KEY_ALIAS) }
            if ($AppBundle) { $a += '-AppBundle' }
            return @(New-Step 'player-android' 'tools/player.ps1' $a)
        }
        'ios' {
            $a = @('ios', '-OutDir', "$artifactBase/artifacts/ios") + $playerCommon
            return @(New-Step 'player-ios-source' 'tools/player.ps1' $a)
        }
        'web' {
            $a = @('web', '-OutDir', "$artifactBase/artifacts/web") + $playerCommon
            return @(New-Step 'player-web' 'tools/player.ps1' $a)
        }
        'minigame' {
            if (!$Project) { throw 'minigame stage requires -Project <path>' }
            $a = @('-Project', $Project, '-Platform', $MiniGamePlatform, '-OutDir', "$artifactBase/artifacts/minigame-$MiniGamePlatform")
            return @(New-Step "mini-game-$MiniGamePlatform" 'tools/mini-game.ps1' $a)
        }
        'hot' {
            $a = @('-OutDir', "$artifactBase/hot")
            if ($Project) { $a += @('-Project', $Project) }
            # Default keeps the 4-phase loop; BE_HOT_FULL=1 opts into the
            # live-settings and reload-schema phases (Linux x64 verified 7/7).
            if ($env:BE_HOT_FULL -eq '1') { $a += @('-IncludeLive', '-IncludeSchema') }
            return @(New-Step 'hot-update-loop' 'tools/verify-hot-update.ps1' $a)
        }
        'shader-lint' {
            return @(New-Step 'shader2d-lint' 'tools/shader2d.ps1' @('-Action', 'lint'))
        }
        'shader-probe' {
            $a = @('-Action', 'probe')
            if ($RequireGpu) { $a += '-RequireGpu' }
            return @(New-Step 'shader2d-probe' 'tools/shader2d.ps1' $a)
        }
        'shader-verify' {
            $a = @('-Action', 'verify')
            if ($RequireGpu) { $a += '-RequireGpu' }
            return @(New-Step 'shader2d-verify' 'tools/shader2d.ps1' $a)
        }
        'gate' {
            return @(Get-StageSteps 'check') + @(Get-StageSteps 'test') + @(Get-StageSteps 'agent') + @(Get-StageSteps 'shader-lint') + @(Get-StageSteps 'visual')
        }
        'smoke' {
            $payload = '{"ok":true,"stage":"smoke"}'
            return @(New-Step 'smoke' '-' @('-Command', "Write-Output '$payload'"))
        }
        'all' {
            return @(Get-StageSteps 'check') + @(Get-StageSteps 'test') + @(Get-StageSteps 'visual') + @(Get-StageSteps 'pack')
        }
        'windows-release' { return @(Get-StageSteps 'windows') + @(Get-StageSteps 'pack-release') }
        'android-release' { return @(Get-StageSteps 'android') }
        'ios-release' { return @(Get-StageSteps 'ios') }
        'web-release' { return @(Get-StageSteps 'web') }
        default {
            $known = 'check,test,agent,kiri,visual,render,pack,windows,android,ios,web,minigame,hot,shader-lint,shader-probe,shader-verify,gate,all,windows-release,android-release,ios-release,web-release,pack-release,smoke'
            if ($Name -match '^(dev|staging|prod)\.') { return (Get-StageSteps ($Name -replace '^[^.]+\.', '')) }
            throw "unknown stage '$Name' (known: $known)"
        }
    }
}

function Resolve-ReportPath {
    if ($ReportPath) { return $ReportPath }
    $safeStage = ($Stage -replace '[^A-Za-z0-9_.-]', '_')
    return Join-Path $artifactBase "ci-report-$safeStage.json"
}

$resolvedOut = if ([IO.Path]::IsPathRooted($OutDir)) { $OutDir } else { Join-Path $Root $OutDir }
$artifactBase = $resolvedOut

if ($Command -eq 'doctor') {
    $git = Get-GitInfo
    [ordered]@{
        schema = 1
        dispatcher = 'ci/blackengine-ci.ps1'
        root = $Root
        pwsh = $PSVersionTable.PSVersion.ToString()
        os = "$([System.Runtime.InteropServices.RuntimeInformation]::OSDescription)"
        arch = "$([System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture)"
        isWindows = $IsWindows
        isMacOS = $IsMacOS
        isLinux = $IsLinux
        hostPlatform = $HostPlatform
        env = $Env
        platform = $Platform
        git = $git
    } | ConvertTo-Json -Depth 5
    exit 0
}

$steps = @(Get-StageSteps $Stage)

if ($Command -eq 'plan') {
    [ordered]@{
        schema = 1
        command = 'plan'
        stage = $Stage
        env = $Env
        platform = $Platform
        hostPlatform = $HostPlatform
        project = $Project
        jobs = $Jobs
        outDir = $artifactBase
        dryRun = [bool]$DryRun
        steps = @($steps | ForEach-Object {
            [ordered]@{
                name = $_.Name
                tool = $_.Tool
                arguments = $_.Arguments
                command = if ($_.Tool -eq '-') { '@powershell ' + (Format-Command 'Write-Output' $_.Arguments) } else { Format-Command $_.Tool $_.Arguments }
            }
        })
    } | ConvertTo-Json -Depth 6
    exit 0
}

if ($Command -eq 'self-test') {
    # Structural checks that need no child processes: every stage resolves to >= 1 step.
    $names = 'check', 'test', 'agent', 'kiri', 'visual', 'render', 'pack', 'windows', 'android', 'ios', 'web', 'hot',
        'shader-lint', 'shader-probe', 'shader-verify', 'gate', 'all',
        'windows-release', 'android-release', 'ios-release', 'web-release', 'pack-release', 'smoke'
    $errors = [System.Collections.Generic.List[string]]::new()
    foreach ($n in $names) {
        try {
            $s = @(Get-StageSteps $n)
            if ($s.Count -lt 1) { $errors.Add("stage $n resolved to 0 steps") }
        } catch { $errors.Add("stage $n failed: $($_.Exception.Message)") }
    }
    if ($Project -eq '') {
        try { Get-StageSteps 'minigame' | Out-Null; $errors.Add('minigame stage without -Project must fail') } catch { }
    }
    $result = [ordered]@{ ok = ($errors.Count -eq 0); stages = $names.Count; errors = @($errors) }
    $result | ConvertTo-Json -Depth 4
    if ($errors.Count -gt 0) { exit 1 }
    exit 0
}

# ---- run ----
$reportFile = Resolve-ReportPath
if (![IO.Path]::IsPathRooted($reportFile)) { $reportFile = Join-Path $Root $reportFile }
$reportDir = Split-Path -Parent $reportFile
if ($reportDir -and !(Test-Path -LiteralPath $reportDir)) { New-Item -ItemType Directory -Path $reportDir -Force | Out-Null }

$startedAt = (Get-Date).ToUniversalTime()
$git = Get-GitInfo
$report = [ordered]@{
    schema = 1
    command = if ($DryRun) { 'dryRun' } else { 'run' }
    stage = $Stage
    env = $Env
    platform = $Platform
    hostPlatform = $HostPlatform
    project = $Project
    jobs = $Jobs
    version = $Version
    startedAt = $startedAt.ToString('o')
    finishedAt = ''
    durationSec = 0.0
    status = 'running'
    host = [ordered]@{
        pwsh = $PSVersionTable.PSVersion.ToString()
        os = "$([System.Runtime.InteropServices.RuntimeInformation]::OSDescription)"
        arch = "$([System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture)"
        isWindows = $IsWindows
        isMacOS = $IsMacOS
        isLinux = $IsLinux
    }
    git = $git
    steps = @()
    artifacts = @()
}

$results = [System.Collections.Generic.List[object]]::new()
$failed = $false
Push-Location $Root
try {
    Write-Host "[ci] env=$Env platform=$Platform stage=$Stage jobs=$Jobs dryRun=$([bool]$DryRun)"
    foreach ($step in $steps) {
        $commandText = if ($step.Tool -eq '-') {
            '@powershell ' + (Format-Command 'Write-Output' $step.Arguments)
        } else { Format-Command $step.Tool $step.Arguments }
        Write-Host "[ci] >> $($step.Name): $commandText"

        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        $exitCode = 0
        $status = 'ok'
        if ($DryRun) {
            $status = 'planned'
        } else {
            $full = if ([IO.Path]::IsPathRooted($step.Tool)) { $step.Tool } else { Join-Path $Root $step.Tool }
            if ($step.Tool -eq '-') {
                $out = & $Pwsh -NoProfile -NonInteractive @($step.Arguments) 2>&1
                $exitCode = $LASTEXITCODE
                $out | ForEach-Object { Write-Host $_ }
            } elseif (!(Test-Path -LiteralPath $full)) {
                Write-Host "[ci] !! missing script: $($step.Tool)"
                $exitCode = 127
            } else {
                & $Pwsh -NoProfile -NonInteractive -File $full @($step.Arguments)
                $exitCode = $LASTEXITCODE
            }
            if ($null -eq $exitCode) { $exitCode = 0 }
            if ($exitCode -ne 0) { $status = 'failed'; $failed = $true }
        }
        $sw.Stop()
        $results.Add([ordered]@{
            name = $step.Name
            tool = $step.Tool
            arguments = @($step.Arguments)
            command = $commandText
            status = $status
            exitCode = $exitCode
            durationSec = [math]::Round($sw.Elapsed.TotalSeconds, 2)
        })
        if ($failed) { break }
    }
} catch {
    $failed = $true
    Write-Host "[ci] !! dispatcher error: $($_.Exception.Message)"
    $results.Add([ordered]@{
        name = 'dispatcher'
        tool = ''
        arguments = @()
        command = ''
        status = 'failed'
        exitCode = 1
        durationSec = 0.0
        error = $_.Exception.Message
    })
} finally {
    Pop-Location
}

$report.steps = @($results)
$artifactsRoot = Join-Path $artifactBase 'artifacts'
if (!$DryRun -and (Test-Path -LiteralPath $artifactsRoot)) {
    $artifacts = @(Get-ChildItem -LiteralPath $artifactsRoot -Recurse -File | Sort-Object FullName | Select-Object -First 200 | ForEach-Object {
        $hash = try { (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant() } catch { '' }
        [ordered]@{
            path = $_.FullName.Substring($Root.Length + 1).Replace('\', '/')
            sizeMB = [math]::Round($_.Length / 1MB, 2)
            sha256 = $hash
        }
    })
    $report.artifacts = @($artifacts)
}
$finished = (Get-Date).ToUniversalTime()
$report.finishedAt = $finished.ToString('o')
$report.durationSec = [math]::Round(($finished - $startedAt).TotalSeconds, 2)
$report.status = if ($DryRun) { 'planned' } elseif ($failed) { 'failed' } else { 'succeeded' }

$json = $report | ConvertTo-Json -Depth 8
Set-Content -LiteralPath $reportFile -Value $json -Encoding utf8NoBOM
Write-Host "[ci] $($report.status) in $($report.durationSec)s -> $reportFile"
if ($failed) { exit 1 }
exit 0
