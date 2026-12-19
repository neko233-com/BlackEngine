// BlackEngine — 多平台多环境发布编排器。
// BuildWorld 单 build 内按参数 RUN_WINDOWS / RUN_ANDROID / RUN_IOS / RUN_WEB / RUN_HOT_UPDATE / RUN_LINUX
// 依次调用 ci/blackengine-ci.ps1（由 BuildWorld 单流水线内联调度，不再依赖外部任务）；未选中的平台阶段直接跳过。
import { definePipeline, parameter, step, stage } from '@buildworld/pipeline'

export default definePipeline({
  name: 'blackengine-release',
  description: 'BlackEngine multi-platform multi-environment release orchestrator',
  artifacts: ['build/ci/*.json', 'build/ci/artifacts/*/*', 'build/ci/hot/*', 'build/ci/*/*.json', 'build/ci/*/artifacts/*/*', 'build/ci/*/hot/*'],
  timeoutSec: 1800,
  disableConcurrent: true,
  parameters: [
    parameter('DEPLOY_ENV', 'choice', { choices: ['dev', 'staging', 'prod'], default: 'dev', required: true, description: '目标环境' }),
    parameter('VERSION', 'string', { default: '', description: '透传平台发布阶段（pack 版本号）' }),
    parameter('PROJECT_DIR', 'string', { default: '', description: '可选项目目录' }),
    parameter('JOBS', 'string', { default: '4', description: '测试并行度' }),
    parameter('UPDATE_URL', 'string', { default: '', description: '可选热更源 URL' }),
    parameter('PUBLIC_KEY', 'string', { default: '', description: '可选热更验签公钥' }),
    parameter('RUN_WINDOWS', 'boolean', { default: true, description: '运行 Windows 发布阶段（windows-release）' }),
    parameter('RUN_ANDROID', 'boolean', { default: true, description: '运行 Android 发布阶段（android-release）' }),
    parameter('RUN_IOS', 'boolean', { default: false, description: '运行 iOS 发布阶段（ios-release，需 macOS 构建机）' }),
    parameter('RUN_WEB', 'boolean', { default: true, description: '运行 Web 发布阶段（web-release）' }),
    parameter('RUN_HOT_UPDATE', 'boolean', { default: true, description: '运行热更验证（hot）' }),
    parameter('RUN_LINUX', 'boolean', { default: false, description: '运行 Linux 门禁（gate，不打包）' }),
    parameter('BE_HOT_FULL', 'boolean', { default: false, description: 'hot 阶段追加 -IncludeLive -IncludeSchema（对应 BE_HOT_FULL=1）' }),
  ],
  stages: [
    stage('validate-selection', step('at-least-one', 'pwsh', `
$ErrorActionPreference = 'Stop'
$selected = @()
foreach ($name in @('RUN_WINDOWS', 'RUN_ANDROID', 'RUN_IOS', 'RUN_WEB', 'RUN_HOT_UPDATE', 'RUN_LINUX')) {
  if ([Environment]::GetEnvironmentVariable($name) -eq 'true') { $selected += $name }
}
if ($selected.Count -eq 0) { Write-Error '至少选择 RUN_WINDOWS / RUN_ANDROID / RUN_IOS / RUN_WEB / RUN_HOT_UPDATE / RUN_LINUX 之一'; exit 1 }
Write-Host "release env=$($env:DEPLOY_ENV) version=$($env:VERSION) selected=$($selected -join ',')"
`)),
    stage('windows', step('windows-release', 'pwsh', `
$ErrorActionPreference = 'Stop'
if ($env:RUN_WINDOWS -ne 'true') { Write-Host 'SKIP windows (RUN_WINDOWS=false)'; exit 0 }
$pwsh = if ([Environment]::ProcessPath) { [Environment]::ProcessPath } else { (Get-Process -Id $PID).Path }
$a = @('run', '-Stage', 'windows-release', '-Env', $env:DEPLOY_ENV, '-Jobs', $env:JOBS)
if ($env:PROJECT_DIR) { $a += @('-Project', $env:PROJECT_DIR) }
if ($env:VERSION) { $a += @('-Version', $env:VERSION) }
if ($env:UPDATE_URL) { $a += @('-UpdateUrl', $env:UPDATE_URL) }
if ($env:PUBLIC_KEY) { $a += @('-PublicKey', $env:PUBLIC_KEY) }
& $pwsh -NoProfile -NonInteractive -File ci/blackengine-ci.ps1 @a
exit $LASTEXITCODE
`), { dependsOn: ['validate-selection'] }),
    stage('android', step('android-release', 'pwsh', `
$ErrorActionPreference = 'Stop'
if ($env:RUN_ANDROID -ne 'true') { Write-Host 'SKIP android (RUN_ANDROID=false)'; exit 0 }
$pwsh = if ([Environment]::ProcessPath) { [Environment]::ProcessPath } else { (Get-Process -Id $PID).Path }
$a = @('run', '-Stage', 'android-release', '-Env', $env:DEPLOY_ENV, '-Jobs', $env:JOBS)
if ($env:PROJECT_DIR) { $a += @('-Project', $env:PROJECT_DIR) }
if ($env:VERSION) { $a += @('-Version', $env:VERSION) }
if ($env:UPDATE_URL) { $a += @('-UpdateUrl', $env:UPDATE_URL) }
if ($env:PUBLIC_KEY) { $a += @('-PublicKey', $env:PUBLIC_KEY) }
& $pwsh -NoProfile -NonInteractive -File ci/blackengine-ci.ps1 @a
exit $LASTEXITCODE
`), { dependsOn: ['windows'] }),
    stage('ios', step('ios-release', 'pwsh', `
$ErrorActionPreference = 'Stop'
if ($env:RUN_IOS -ne 'true') { Write-Host 'SKIP ios (RUN_IOS=false)'; exit 0 }
$pwsh = if ([Environment]::ProcessPath) { [Environment]::ProcessPath } else { (Get-Process -Id $PID).Path }
$a = @('run', '-Stage', 'ios-release', '-Env', $env:DEPLOY_ENV, '-Jobs', $env:JOBS)
if ($env:PROJECT_DIR) { $a += @('-Project', $env:PROJECT_DIR) }
if ($env:VERSION) { $a += @('-Version', $env:VERSION) }
if ($env:UPDATE_URL) { $a += @('-UpdateUrl', $env:UPDATE_URL) }
if ($env:PUBLIC_KEY) { $a += @('-PublicKey', $env:PUBLIC_KEY) }
& $pwsh -NoProfile -NonInteractive -File ci/blackengine-ci.ps1 @a
exit $LASTEXITCODE
`), { dependsOn: ['android'] }),
    stage('web', step('web-release', 'pwsh', `
$ErrorActionPreference = 'Stop'
if ($env:RUN_WEB -ne 'true') { Write-Host 'SKIP web (RUN_WEB=false)'; exit 0 }
$pwsh = if ([Environment]::ProcessPath) { [Environment]::ProcessPath } else { (Get-Process -Id $PID).Path }
$a = @('run', '-Stage', 'web-release', '-Env', $env:DEPLOY_ENV, '-Jobs', $env:JOBS)
if ($env:PROJECT_DIR) { $a += @('-Project', $env:PROJECT_DIR) }
if ($env:VERSION) { $a += @('-Version', $env:VERSION) }
if ($env:UPDATE_URL) { $a += @('-UpdateUrl', $env:UPDATE_URL) }
if ($env:PUBLIC_KEY) { $a += @('-PublicKey', $env:PUBLIC_KEY) }
& $pwsh -NoProfile -NonInteractive -File ci/blackengine-ci.ps1 @a
exit $LASTEXITCODE
`), { dependsOn: ['ios'] }),
    stage('hot-update', step('hot', 'pwsh', `
$ErrorActionPreference = 'Stop'
if ($env:RUN_HOT_UPDATE -ne 'true') { Write-Host 'SKIP hot-update (RUN_HOT_UPDATE=false)'; exit 0 }
$pwsh = if ([Environment]::ProcessPath) { [Environment]::ProcessPath } else { (Get-Process -Id $PID).Path }
if ($env:BE_HOT_FULL -eq 'true' -or $env:BE_HOT_FULL -eq '1') { $env:BE_HOT_FULL = '1' } else { $env:BE_HOT_FULL = '0' }
$a = @('run', '-Stage', 'hot', '-Env', $env:DEPLOY_ENV, '-Jobs', $env:JOBS, '-OutDir', (Join-Path 'build/ci' $env:DEPLOY_ENV))
if ($env:PROJECT_DIR) { $a += @('-Project', $env:PROJECT_DIR) }
& $pwsh -NoProfile -NonInteractive -File ci/blackengine-ci.ps1 @a
exit $LASTEXITCODE
`), { dependsOn: ['web'] }),
    stage('linux', step('linux-gate', 'pwsh', `
$ErrorActionPreference = 'Stop'
if ($env:RUN_LINUX -ne 'true') { Write-Host 'SKIP linux (RUN_LINUX=false)'; exit 0 }
$pwsh = if ([Environment]::ProcessPath) { [Environment]::ProcessPath } else { (Get-Process -Id $PID).Path }
if ($env:BE_HOT_FULL -eq 'true' -or $env:BE_HOT_FULL -eq '1') { $env:BE_HOT_FULL = '1' } else { $env:BE_HOT_FULL = '0' }
$a = @('run', '-Stage', 'gate', '-Env', $env:DEPLOY_ENV, '-Jobs', $env:JOBS)
if ($env:PROJECT_DIR) { $a += @('-Project', $env:PROJECT_DIR) }
& $pwsh -NoProfile -NonInteractive -File ci/blackengine-ci.ps1 @a
exit $LASTEXITCODE
`), { dependsOn: ['hot-update'] }),
  ],
})
