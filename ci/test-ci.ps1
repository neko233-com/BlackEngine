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
Check 'self-test knew 23 stages' ($r.Json -and $r.Json.stages -eq 23)

$r = Invoke-Json @('plan', '-Stage', 'windows-release', '-Project', 'build/garden', '-Version', '0.3.1', '-UpdateUrl', 'https://feed.invalid/', '-PublicKey', 'abcd', '-Env', 'staging')
Check 'plan windows-release exits 0' ($r.ExitCode -eq 0) $r.Text
$names = @($r.Json.steps | ForEach-Object name)
Check 'windows-release has player + full release pack' (($names -join ',') -eq 'player-windows,pack-engine-release') ($names -join ',')
$win = $r.Json.steps[0]
Check 'windows stage carries project' ($win.arguments -contains 'build/garden')
Check 'windows stage carries update url' ($win.arguments -contains 'https://feed.invalid/')
Check 'windows stage carries public key' ($win.arguments -contains 'abcd')
Check 'windows stage writes under ci artifacts' ($win.arguments -contains 'build/ci/artifacts/windows')
Check 'release pack stage carries version' ($r.Json.steps[1].arguments -contains '0.3.1')
Check 'release pack stage captures artifacts under build' (($r.Json.steps[1].arguments -join ' ') -match 'build/ci/artifacts/release-')

$r = Invoke-Json @('plan', '-Stage', 'all', '-Env', 'prod', '-Jobs', '6', '-RequireNativeCoverage')
$names = @($r.Json.steps | ForEach-Object name)
Check 'all expands to 4 stages' (($names -join ',') -eq 'environment,tests,verify-shots,pack-engine') ($names -join ',')
Check 'all test stage keeps jobs=6' ($r.Json.steps[1].arguments -contains '6')
Check 'all test stage honors RequireNativeCoverage' ($r.Json.steps[1].arguments -contains '-RequireNativeCoverage')
Check 'all visual stage calls be verify-shots' ($r.Json.steps[2].tool -eq 'tools/be.ps1' -and ($r.Json.steps[2].arguments -join ' ') -eq 'verify-shots')

$r = Invoke-Json @('plan', '-Stage', 'visual')
Check 'visual stage is be verify-shots' ($r.ExitCode -eq 0 -and $r.Json.steps.Count -eq 1 -and $r.Json.steps[0].command -eq 'tools/be.ps1 verify-shots') $r.Text

$r = Invoke-Json @('plan', '-Stage', 'agent')
Check 'agent stage runs test-agent.ps1' ($r.ExitCode -eq 0 -and $r.Json.steps.Count -eq 1 -and $r.Json.steps[0].tool -eq 'scripts/test-agent.ps1') $r.Text

$r = Invoke-Json @('plan', '-Stage', 'kiri', '-OutDir', 'build/ci/kiri-plan')
Check 'kiri stage runs verify-kiri.ps1' ($r.ExitCode -eq 0 -and $r.Json.steps.Count -eq 1 -and $r.Json.steps[0].tool -eq 'scripts/verify-kiri.ps1') $r.Text
Check 'kiri stage writes own report' (($r.Json.steps[0].arguments -join ' ') -match 'kiri-verify\.json') ($r.Json.steps[0].arguments -join ' ')
Check 'kiri stage runs full Linux+Windows scope' (($r.Json.steps[0].arguments -join ' ') -match '-Scope\s+All') ($r.Json.steps[0].arguments -join ' ')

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
Check 'gate expands to check+test+agent+shader-lint+visual' (($gateNames -join ',') -eq 'environment,tests,agent-cli,shader2d-lint,verify-shots') ($gateNames -join ',')
Check 'plan records env' ($r.Json.env -eq 'staging')

$shaderDry = Join-Path $out 'shader-dry.json'
$r = Invoke-Json @('run', '-Stage', 'shader-lint', '-DryRun', '-ReportPath', $shaderDry)
Check 'shader dry-run exits 0' ($r.ExitCode -eq 0) $r.Text
$rep = Get-Content -LiteralPath $shaderDry -Raw | ConvertFrom-Json -AsHashtable
Check 'shader dry-run planned' ($rep.status -eq 'planned' -and $rep.steps[0].status -eq 'planned')

Check 'shader2d.ps1 target exists' (Test-Path -LiteralPath (Join-Path $root 'tools/shader2d.ps1'))

# ---- BuildWorld pipeline static audit: registry, dry-run plan, dispatcher stage sync ----
$dispatcherText = Get-Content -LiteralPath $ci -Raw
$known = @()
if ($dispatcherText -match "\`$known = '([^']+)'") {
    $known = ($Matches[1] -split ',') | ForEach-Object { $_.Trim() } | Where-Object { $_ }
}
Check 'parsed dispatcher known stages' ($known.Count -ge 20) ($known -join ',')

$buildworldDir = Join-Path $root 'ci/buildworld'
$registryPath = Join-Path $buildworldDir 'projects.json'
Check 'buildworld registry exists' (Test-Path -LiteralPath $registryPath)
$bwRegistry = $null
if (Test-Path -LiteralPath $registryPath) { $bwRegistry = Get-Content -LiteralPath $registryPath -Raw | ConvertFrom-Json -AsHashtable }
Check 'buildworld registry schema 1' ($bwRegistry -and $bwRegistry.schema -eq 1)
$bwProjects = if ($bwRegistry) { @($bwRegistry.projects) } else { @() }
Check 'buildworld registry has 24 projects (8 platforms x 3 envs)' ($bwProjects.Count -eq 24) "count=$($bwProjects.Count)"
$bwPlatforms = @($bwProjects | ForEach-Object { $_.platform } | Select-Object -Unique | Sort-Object)
Check 'buildworld registry covers 8 platforms' ($bwPlatforms.Count -eq 8) ($bwPlatforms -join ',')
$bwEnvs = @($bwProjects | ForEach-Object { $_.env } | Select-Object -Unique | Sort-Object)
Check 'buildworld registry covers dev/staging/prod' (($bwEnvs -join ',') -eq 'dev,prod,staging') ($bwEnvs -join ',')
$pipelinePaths = @($bwProjects | ForEach-Object { $_.pipeline_scm_path } | Select-Object -Unique | Sort-Object)
Check 'buildworld registry references 8 pipelines' ($pipelinePaths.Count -eq 8) ($pipelinePaths -join ',')

$legacyName = 'ci/' + 'jen' + 'kins'
Check 'CI directory uses BuildWorld layout' (-not (Test-Path -LiteralPath (Join-Path $root $legacyName)) -and (Test-Path -LiteralPath $buildworldDir -PathType Container))
$legacyFiles = @(Get-ChildItem -LiteralPath (Join-Path $root 'ci') -Recurse -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -like ('Jen' + 'kinsfile.*') })
Check 'CI pipeline files live under BuildWorld directory' ($legacyFiles.Count -eq 0 -and @(Get-ChildItem -LiteralPath (Join-Path $buildworldDir 'pipelines') -Filter '*.pipeline.ts' -File).Count -eq 8) "legacy=$($legacyFiles.Count)"

# ---- MCP convergence: engine CLI only, no standalone server/transport ----
foreach ($removed in @('src/McpServer.wang', 'src/tools/McpTransport.wang', 'tests/McpTransport.test.wang', 'tests/McpReadLine.repro.wang', 'docs/mcp-aot.md', 'docs/agent-mcp.md')) {
    Check "standalone MCP file removed: $removed" (-not (Test-Path -LiteralPath (Join-Path $root $removed)))
}
Check 'engine CLI doc exists' (Test-Path -LiteralPath (Join-Path $root 'docs/agent-cli.md'))
Check 'tool registry module exists' (Test-Path -LiteralPath (Join-Path $root 'src/tools/ToolRegistry.wang'))
Check 'editor tools module exists' (Test-Path -LiteralPath (Join-Path $root 'src/editor/EditorTools.wang'))
Check 'agent CLI test script exists' (Test-Path -LiteralPath (Join-Path $root 'scripts/test-agent.ps1'))
Check 'kiri verification script exists' (Test-Path -LiteralPath (Join-Path $root 'scripts/verify-kiri.ps1'))
Check 'kiri verification doc exists' (Test-Path -LiteralPath (Join-Path $root 'docs/kiri.md'))
Check 'kiri Linux Dockerfile exists' (Test-Path -LiteralPath (Join-Path $root 'ci/kiri/Dockerfile.linux-x86'))
Check 'kiri Windows Dockerfile exists' (Test-Path -LiteralPath (Join-Path $root 'ci/kiri/Dockerfile.windows-x86'))
Check 'kiri Windows smoke source exists' (Test-Path -LiteralPath (Join-Path $root 'scripts/kiri/windows-smoke.wang'))

$envWhitelist = @('dev', 'staging', 'prod', 'wechat', 'douyin')
$pipelineFiles = @()
foreach ($rel in $pipelinePaths) {
    $full = Join-Path $root $rel
    Check "buildworld pipeline exists: $rel" (Test-Path -LiteralPath $full)
    if (-not (Test-Path -LiteralPath $full)) { continue }
    $pipelineFiles += Get-Item -LiteralPath $full
    $text = Get-Content -LiteralPath $full -Raw
    Check "$rel calls dispatcher" ($text -match 'ci/blackengine-ci\.ps1')
    Check "$rel declares DEPLOY_ENV" ($text -match 'DEPLOY_ENV')
    Check "$rel uses pwsh steps" ($text -match "'pwsh'")
    Check "$rel has no legacy CI reference" ($text -notmatch ('Jen' + 'kins'))
    foreach ($m in [regex]::Matches($text, "choices:\s*\[([^\]]+)\]")) {
        $tokens = [regex]::Matches($m.Groups[1].Value, "'([^']+)'") | ForEach-Object { $_.Groups[1].Value }
        foreach ($t in $tokens) {
            if ($envWhitelist -contains $t) { continue }
            Check "$rel choice '$t' is a dispatcher stage" ($known -contains $t)
        }
    }
}
$commonText = ($pipelineFiles | Where-Object { $_.Name -eq 'blackengine-common.pipeline.ts' } | ForEach-Object { Get-Content -LiteralPath $_.FullName -Raw })
Check 'common declares BE_HOT_FULL' ($commonText -match "parameter\('BE_HOT_FULL', 'boolean'")
foreach ($stageName in @('check', 'test', 'agent', 'kiri', 'gate', 'all', 'pack', 'shader-lint', 'shader-probe', 'shader-verify', 'hot')) {
    Check "common exposes stage $stageName" ($commonText -match "'$stageName'")
}
$releaseText = ($pipelineFiles | Where-Object { $_.Name -eq 'blackengine-release.pipeline.ts' } | ForEach-Object { Get-Content -LiteralPath $_.FullName -Raw })
foreach ($flag in @('RUN_WINDOWS', 'RUN_ANDROID', 'RUN_IOS', 'RUN_WEB', 'RUN_HOT_UPDATE', 'RUN_LINUX', 'BE_HOT_FULL')) {
    Check "release declares $flag" ($releaseText -match "parameter\('$flag', 'boolean'")
}
Check 'release RUN_LINUX defaults false' ($releaseText -match "parameter\('RUN_LINUX', 'boolean', \{ default: false")

$bwPlanFile = Join-Path $out 'buildworld-plan.json'
$bwPlanText = (& $pwsh -NoProfile -NonInteractive -File (Join-Path $buildworldDir 'plan-buildworld.ps1') -OutFile $bwPlanFile 2>&1 | Out-String)
Check 'buildworld dry-run plan exits 0' ($LASTEXITCODE -eq 0) $bwPlanText
if (Test-Path -LiteralPath $bwPlanFile) {
    $bwPlan = Get-Content -LiteralPath $bwPlanFile -Raw | ConvertFrom-Json -AsHashtable
    Check 'buildworld dry-run plans 24 projects' ($bwPlan.ok -eq $true -and $bwPlan.projects -eq 24 -and $bwPlan.failed -eq 0) "projects=$($bwPlan.projects) failed=$($bwPlan.failed)"
    $orchestrator = @($bwPlan.plan | Where-Object { $_.orchestrator -eq $true })
    Check 'buildworld dry-run covers 3 release orchestrators' ($orchestrator.Count -eq 3) "count=$($orchestrator.Count)"
}
$bwStaticText = (& $pwsh -NoProfile -NonInteractive -File (Join-Path $buildworldDir 'verify-buildworld.ps1') -StaticOnly 2>&1 | Out-String)
Check 'buildworld static verification exits 0' ($LASTEXITCODE -eq 0) $bwStaticText

# Current gameplay payloads use wanglib/1 WANGWBC1. Keep migration fixtures separate.
$buildLibText = Get-Content -LiteralPath (Join-Path $root 'tools/build-wanglib.ps1') -Raw
Check 'build-wanglib accepts wanglib/1 only' ($buildLibText -match 'ValidateSet\(1\)\]\[int\]\$Format\s*=\s*1')
Check 'build-wanglib verifies the compiler WBC output' ($buildLibText.Contains('WANGWBC1') -and $buildLibText.Contains('Invoke-BeProcess $wang @(''build-lib''') -and $buildLibText.Contains("Invoke-ModuleTool @('archive'"))
Check 'build-wanglib uses the selected compiler for the portable graph' ($buildLibText -match 'package-graph\.ps1.*-Portable.*-WangExe \$wang')
Check 'build-wanglib rejects non-1 BE_WANGLIB_FORMAT' ($buildLibText -match 'BE_WANGLIB_FORMAT.*-ne\s+''1''')
Check 'build-wanglib does not override compiler format or add provenance' ($buildLibText -notmatch '--provenance|--format|Fallback\s*=')
$playerText = Get-Content -LiteralPath (Join-Path $root 'tools/player.ps1') -Raw
Check 'player builds the inventory from the staged gameplay entry' (($playerText -match 'build-wanglib\.ps1.*-Action Build.*-StripLevel \$StripLevel.*-PlayerEntry \$entry') -and $playerText.Contains('$asset.ModuleDirectory=$moduleDir'))
foreach ($unit in 'src/Player.wang','src/PlayerGeometry.wang','src/WindowsPlayer.wang','web/Player.wang') {
    $startup=Get-Content -LiteralPath (Join-Path $root $unit) -Raw
    Check "player startup ignores legacy sidecars ($unit)" ($startup -notmatch 'WanglibHost|AutoLoadFromEnv|BE_WHM|BE_WANGLIB')
}
Check 'player omits the migration package' (!$playerText.Contains('packages/wanglib'))
# Historical container tests below are not a supported Player packaging route.
$containerText = Get-Content -LiteralPath (Join-Path $root 'packages/wanglib/src/Container.wang') -Raw
Check 'Container defines WANGLIB v1 as rejected version' ($containerText -match 'VERSION_V1' -and $containerText -match 'WANGLIB\\x02')
$containerTestText = Get-Content -LiteralPath (Join-Path $root 'tests/WanglibContainer.test.wang') -Raw
Check 'tests assert v1 magic rejected' ($containerTestText -match 'V1MagicRejected')
$runtimeTestText = Get-Content -LiteralPath (Join-Path $root 'tests/WanglibRuntime.test.wang') -Raw
Check 'tests assert InstallBytes rejects v1 archive' ($runtimeTestText -match 'InstallBytesRejectsV1Archive')
Check 'real wanglib/2 e2e fixtures tracked' ((Test-Path -LiteralPath (Join-Path $root 'tests/fixtures/wanglib-e2e/gen1.wanglib')) -and (Test-Path -LiteralPath (Join-Path $root 'tests/fixtures/wanglib-e2e/gen2.wanglib')))
Check 'real Cranelift WHM1 fixture tracked' (Test-Path -LiteralPath (Join-Path $root 'tests/fixtures/wanglib-e2e/wyabi_probe.whm'))
$wanglibRuntimeText = Get-Content -LiteralPath (Join-Path $root 'src/runtime/WanglibRuntime.wang') -Raw
Check 'runtime exposes WHM1 auto-entry dispatch' ($wanglibRuntimeText -match 'pub fn InvokeAot' -and $wanglibRuntimeText -match 'pub fn BindAotNativeEntry' -and $wanglibRuntimeText -match 'pub fn DispatchResolved')
Check 'runtime exposes hot GC lifecycle and shutdown' ($wanglibRuntimeText -match 'pub fn HotInstallWithGc' -and $wanglibRuntimeText -match 'pub fn HotCollectAot' -and $wanglibRuntimeText -match 'pub fn HotShutdown')
$wanglibDoc = Get-Content -LiteralPath (Join-Path $root 'docs/wanglib.md') -Raw
Check 'wanglib doc no longer describes format-1 default' ($wanglibDoc -notmatch '默认\s*`-Format 1`')

# ---- pure pwsh + Wang rule: no banned interpreter in CI sources ----
$ciSources = @((Join-Path $root 'ci/blackengine-ci.ps1'), (Join-Path $root 'scripts/test-agent.ps1'), (Join-Path $root 'scripts/verify-kiri.ps1')) + @($pipelineFiles.FullName) + @((Join-Path $buildworldDir 'buildworld-common.ps1'), (Join-Path $buildworldDir 'register-projects.ps1'), (Join-Path $buildworldDir 'verify-buildworld.ps1'), (Join-Path $buildworldDir 'plan-buildworld.ps1'))
foreach ($src in $ciSources) {
    $srcText = Get-Content -LiteralPath $src -Raw
    $name = [IO.Path]::GetFileName($src)
    $banned = [regex]::IsMatch($srcText, '(^|[\s;&|])(python3|python\.exe|python)(\s|$)', 'Multiline')
    Check "$name has no banned interpreter" (-not $banned)
}

Write-Host "result: $script:passed passed, $script:failed failed"
if ($script:failed -gt 0) { exit 1 }
exit 0
