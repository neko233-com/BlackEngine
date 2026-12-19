#requires -Version 7.5
# Offline checks for ci/blackengine-ci.ps1. Never runs a heavy build stage.
param([string]$OutDir = 'build/ci/test')
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'scripts/platform.ps1')
$hostPlatform = Get-BeHostPlatform
$ci = Join-Path $root 'ci/blackengine-ci.ps1'
$pwsh = if ([Environment]::ProcessPath) { [Environment]::ProcessPath } else { (Get-Process -Id $PID).Path }
$out = if ([IO.Path]::IsPathRooted($OutDir)) { $OutDir } else { Join-Path $root $OutDir }
New-Item -ItemType Directory -Path $out -Force | Out-Null

$script:passed = 0
$script:failed = 0
function Check([string]$Name, [bool]$Condition, [string]$Detail = '') {
    if ($Condition) { $script:passed++; Write-Host "PASS $Name" }
    else { $script:failed++; Write-Host "FAIL $Name $Detail" }
}
function Invoke-Ci([string[]]$Arguments) {
    $text = (& $pwsh -NoProfile -NonInteractive -File $ci @Arguments 2>&1 | Out-String)
    return [pscustomobject]@{ ExitCode = $LASTEXITCODE; Text = $text }
}
function Invoke-Json([string[]]$Arguments) {
    $r = Invoke-Ci $Arguments
    $parsed = $null
    try { $parsed = $r.Text | ConvertFrom-Json -Depth 12 } catch { }
    return [pscustomobject]@{ ExitCode = $r.ExitCode; Text = $r.Text; Json = $parsed }
}

$r = Invoke-Json @('self-test')
Check 'self-test exits 0' ($r.ExitCode -eq 0) $r.Text
Check 'self-test ok' ($r.Json -and $r.Json.ok -eq $true) $r.Text
Check 'self-test knew 21 stages' ($r.Json -and $r.Json.stages -eq 21)

$r = Invoke-Json @('plan', '-Stage', 'windows-release', '-Project', 'build/garden', '-Version', '0.3.1', '-UpdateUrl', 'https://feed.invalid/', '-PublicKey', 'abcd', '-Env', 'staging')
Check 'plan windows-release exits 0' ($r.ExitCode -eq 0) $r.Text
$names = @($r.Json.steps | ForEach-Object name)
Check 'windows-release has player + pack' (($names -join ',') -eq 'player-windows,pack-engine') ($names -join ',')
$win = $r.Json.steps[0]
Check 'windows stage carries project' ($win.arguments -contains 'build/garden')
Check 'windows stage carries update url' ($win.arguments -contains 'https://feed.invalid/')
Check 'windows stage carries public key' ($win.arguments -contains 'abcd')
Check 'windows stage writes under ci artifacts' ($win.arguments -contains 'build/ci/artifacts/windows')
Check 'pack stage carries version' ($r.Json.steps[1].arguments -contains '0.3.1')

$r = Invoke-Json @('plan', '-Stage', 'all', '-Env', 'prod', '-Jobs', '6', '-RequireNativeCoverage')
$names = @($r.Json.steps | ForEach-Object name)
Check 'all expands to 4 stages' (($names -join ',') -eq 'environment,tests,verify-shots,pack-engine') ($names -join ',')
Check 'all test stage keeps jobs=6' ($r.Json.steps[1].arguments -contains '6')
Check 'all test stage honors RequireNativeCoverage' ($r.Json.steps[1].arguments -contains '-RequireNativeCoverage')
Check 'all visual stage calls be verify-shots' ($r.Json.steps[2].tool -eq 'tools/be.ps1' -and ($r.Json.steps[2].arguments -join ' ') -eq 'verify-shots')

$r = Invoke-Json @('plan', '-Stage', 'visual')
Check 'visual stage is be verify-shots' ($r.ExitCode -eq 0 -and $r.Json.steps.Count -eq 1 -and $r.Json.steps[0].command -eq 'tools/be.ps1 verify-shots') $r.Text

$r = Invoke-Json @('plan', '-Stage', 'windows-release', '-Env', 'staging')
Check 'relative artifacts base stays inside workspace' ((($r.Json.outDir -replace '\\', '/')) -eq ((Join-Path $root 'build/ci') -replace '\\', '/')) "$($r.Json.outDir)"

$smokeReport = Join-Path $out 'smoke-report.json'
$r = Invoke-Json @('run', '-Stage', 'smoke', '-ReportPath', $smokeReport, '-Env', 'dev', '-Platform', 'auto')
Check 'smoke run exits 0' ($r.ExitCode -eq 0) $r.Text
Check 'smoke report exists' (Test-Path -LiteralPath $smokeReport)
$rep = Get-Content -LiteralPath $smokeReport -Raw | ConvertFrom-Json -AsHashtable
Check 'report status succeeded' ($rep.status -eq 'succeeded') "$($rep.status)"
Check 'report env recorded' ($rep.env -eq 'dev')
Check 'report auto resolves host platform' ($rep.platform -eq $hostPlatform -and $rep.hostPlatform -eq $hostPlatform) "$($rep.platform)/$($rep.hostPlatform) vs $hostPlatform"
Check 'report has git commit' ([string]$rep.git.commit -match '^[0-9a-f]{40}$') "$($rep.git.commit)"
Check 'report has one ok step' ($rep.steps.Count -eq 1 -and $rep.steps[0].status -eq 'ok' -and $rep.steps[0].exitCode -eq 0)
Check 'report has host version' ($rep.host.pwsh -match '^\d+\.\d+')

$r = Invoke-Json @('plan', '-Stage', 'check', '-Platform', 'windows')
Check 'explicit platform override preserved' ($r.ExitCode -eq 0 -and $r.Json.platform -eq 'windows') $r.Text
$r = Invoke-Json @('doctor')
Check 'doctor platform auto resolves host' ($r.ExitCode -eq 0 -and $r.Json.platform -eq $hostPlatform -and $r.Json.hostPlatform -eq $hostPlatform) $r.Text

$dryReport = Join-Path $out 'pack-dry.json'
$r = Invoke-Json @('run', '-Stage', 'pack', '-DryRun', '-Version', '9.9.9', '-ReportPath', $dryReport)
Check 'dry-run exits 0' ($r.ExitCode -eq 0) $r.Text
$rep = Get-Content -LiteralPath $dryReport -Raw | ConvertFrom-Json -AsHashtable
Check 'dry-run report planned' ($rep.status -eq 'planned' -and $rep.steps[0].status -eq 'planned')
Check 'dry-run did not build dist zip 9.9.9' (-not (Test-Path -LiteralPath (Join-Path $root 'dist/blackengine-9.9.9-windows-x64.zip')))

$r = Invoke-Ci @('run', '-Stage', 'minigame')
Check 'minigame without Project fails' ($r.ExitCode -ne 0) $r.Text
Check 'minigame error explains Project' ($r.Text -match 'requires -Project')

$r = Invoke-Ci @('plan', '-Stage', 'nope-stage')
Check 'unknown stage fails' ($r.ExitCode -ne 0) $r.Text

$r = Invoke-Json @('doctor')
Check 'doctor reports host fields' ($r.ExitCode -eq 0 -and $r.Json.schema -eq 1 -and $r.Json.dispatcher -eq 'ci/blackengine-ci.ps1') $r.Text

# ---- shader2d diagnose stages (offline lint / probe / GPU verify) ----
$r = Invoke-Json @('plan', '-Stage', 'shader-lint')
Check 'shader-lint exits 0' ($r.ExitCode -eq 0) $r.Text
Check 'shader-lint tool shader2d.ps1' ($r.Json.steps.Count -eq 1 -and $r.Json.steps[0].tool -eq 'tools/shader2d.ps1') $r.Text
Check 'shader-lint action lint' ($r.Json.steps[0].arguments -contains 'lint')

$r = Invoke-Json @('plan', '-Stage', 'shader-verify', '-RequireGpu')
Check 'shader-verify exits 0' ($r.ExitCode -eq 0) $r.Text
Check 'shader-verify action verify' ($r.Json.steps[0].arguments -contains 'verify')
Check 'shader-verify carries RequireGpu' ($r.Json.steps[0].arguments -contains '-RequireGpu')

$r = Invoke-Json @('plan', '-Stage', 'shader-probe')
Check 'shader-probe exits 0' ($r.ExitCode -eq 0) $r.Text
Check 'shader-probe without RequireGpu omits flag' (-not ($r.Json.steps[0].arguments -contains '-RequireGpu'))

$r = Invoke-Json @('plan', '-Stage', 'hot', '-Project', 'build/garden')
Check 'hot calls verify-hot-update' ($r.Json.steps[0].tool -eq 'tools/verify-hot-update.ps1')
Check 'hot carries project' ($r.Json.steps[0].arguments -contains 'build/garden')
Check 'hot writes under ci/hot' (($r.Json.steps[0].arguments -join ' ') -match 'build/ci/hot')

$r = Invoke-Json @('plan', '-Stage', 'gate', '-Env', 'staging')
$gateNames = @($r.Json.steps | ForEach-Object name)
Check 'gate expands to check+test+shader-lint+visual' (($gateNames -join ',') -eq 'environment,tests,shader2d-lint,verify-shots') ($gateNames -join ',')
Check 'plan records env' ($r.Json.env -eq 'staging')

$shaderDry = Join-Path $out 'shader-dry.json'
$r = Invoke-Json @('run', '-Stage', 'shader-lint', '-DryRun', '-ReportPath', $shaderDry)
Check 'shader dry-run exits 0' ($r.ExitCode -eq 0) $r.Text
$rep = Get-Content -LiteralPath $shaderDry -Raw | ConvertFrom-Json -AsHashtable
Check 'shader dry-run planned' ($rep.status -eq 'planned' -and $rep.steps[0].status -eq 'planned')

Check 'shader2d.ps1 target exists' (Test-Path -LiteralPath (Join-Path $root 'tools/shader2d.ps1'))

# ---- Jenkinsfile static audit: dispatcher stage names stay in sync ----
$dispatcherText = Get-Content -LiteralPath $ci -Raw
$known = @()
if ($dispatcherText -match "\`$known = '([^']+)'") {
    $known = ($Matches[1] -split ',') | ForEach-Object { $_.Trim() } | Where-Object { $_ }
}
Check 'parsed dispatcher known stages' ($known.Count -ge 20) ($known -join ',')

$jenkinsDir = Join-Path $root 'ci/jenkins'
$jenkinsFiles = @(Get-ChildItem -LiteralPath $jenkinsDir -Filter 'Jenkinsfile.*' | Sort-Object Name)
Check 'found Jenkinsfiles' ($jenkinsFiles.Count -ge 8) "count=$($jenkinsFiles.Count)"
$envWhitelist = @('dev', 'staging', 'prod', 'wechat', 'douyin')
foreach ($jf in $jenkinsFiles) {
    $text = Get-Content -LiteralPath $jf.FullName -Raw
    $isRelease = $jf.Name -eq 'Jenkinsfile.release'
    if (-not $isRelease) {
        Check "$($jf.Name) calls dispatcher" ($text -match 'ci/blackengine-ci\.ps1')
    }
    Check "$($jf.Name) declares DEPLOY_ENV" ($text -match 'DEPLOY_ENV')
    foreach ($m in [regex]::Matches($text, "choices:\s*\[([^\]]+)\]")) {
        $tokens = [regex]::Matches($m.Groups[1].Value, "'([^']+)'") | ForEach-Object { $_.Groups[1].Value }
        foreach ($t in $tokens) {
            if ($envWhitelist -contains $t) { continue }
            Check "$($jf.Name) choice '$t' is a dispatcher stage" ($known -contains $t)
        }
    }
}

$linuxFile = Join-Path $jenkinsDir 'Jenkinsfile.linux'
Check 'Jenkinsfile.linux exists' (Test-Path -LiteralPath $linuxFile)
if (Test-Path -LiteralPath $linuxFile) {
    $linuxText = Get-Content -LiteralPath $linuxFile -Raw
    Check 'linux gate defaults be-linux label' ($linuxText -match 'be-linux')
    Check 'linux gate exposes gate stage' ($linuxText -match "'gate'")
    Check 'linux gate archives build/ci' ($linuxText -match "build/ci/\*\*")
}

# ---- pure pwsh + Wang rule: no banned interpreter in CI sources ----
$ciSources = @((Join-Path $root 'ci/blackengine-ci.ps1')) + @($jenkinsFiles.FullName)
foreach ($src in $ciSources) {
    $srcText = Get-Content -LiteralPath $src -Raw
    $name = [IO.Path]::GetFileName($src)
    $banned = [regex]::IsMatch($srcText, '(^|[\s;&|])(python3|python\.exe|python)(\s|$)', 'Multiline')
    Check "$name has no banned interpreter" (-not $banned)
}

Write-Host "result: $script:passed passed, $script:failed failed"
if ($script:failed -gt 0) { exit 1 }
exit 0