// BlackEngine — 热更本地全流程验证（tools/verify-hot-update.ps1）+ 多环境签名更新演练。
// 不依赖线上服务：本地 HTTPS 回环、临时密钥、隔离缓存；产物与报告归档到 build/ci/<env>。
import { definePipeline, parameter, step, stage } from '@buildworld/pipeline'

export default definePipeline({
  name: 'blackengine-hot-update',
  description: 'BlackEngine local signed hot-update verification',
  artifacts: ['build/ci/*.json', 'build/ci/artifacts/*/*', 'build/ci/hot/*', 'build/ci/*/*.json', 'build/ci/*/artifacts/*/*', 'build/ci/*/hot/*'],
  timeoutSec: 3600,
  disableConcurrent: true,
  parameters: [
    parameter('HOT_STAGE', 'choice', { choices: ['hot', 'test', 'check'], default: 'hot', required: true, description: 'hot=完整热更验证；test=引擎测试' }),
    parameter('DEPLOY_ENV', 'choice', { choices: ['dev', 'staging', 'prod'], default: 'dev', required: true, description: '目标环境（记录到报告，隔离产物目录）' }),
    parameter('PROJECT_DIR', 'string', { default: '', description: '可选：指定项目做 signed update 演练（空则用内置夹具）' }),
    parameter('JOBS', 'string', { default: '4', description: 'test 阶段并行度' }),
    parameter('BE_HOT_FULL', 'boolean', { default: false, description: 'hot 阶段追加 -IncludeLive -IncludeSchema（对应 BE_HOT_FULL=1）' }),
  ],
  stages: [
    stage('host-check', step('hot-host', 'pwsh', `
$ErrorActionPreference = 'Stop'
$v = [version]$PSVersionTable.PSVersion
Write-Host "host=$([System.Runtime.InteropServices.RuntimeInformation]::OSDescription) pwsh=$($v.ToString())"
if ($v -lt [version]'7.5') { Write-Error 'pwsh >= 7.5 required'; exit 1 }
if (-not (Get-Command node -ErrorAction SilentlyContinue)) { Write-Error 'Node 22+ required for local HTTPS feed'; exit 1 }
`)),
    stage('ci', step('dispatcher', 'pwsh', `
$ErrorActionPreference = 'Stop'
$pwsh = if ([Environment]::ProcessPath) { [Environment]::ProcessPath } else { (Get-Process -Id $PID).Path }
if ($env:BE_HOT_FULL -eq 'true' -or $env:BE_HOT_FULL -eq '1') { $env:BE_HOT_FULL = '1' } else { $env:BE_HOT_FULL = '0' }
$a = @('run', '-Stage', $env:HOT_STAGE, '-Env', $env:DEPLOY_ENV, '-Jobs', $env:JOBS, '-OutDir', (Join-Path 'build/ci' $env:DEPLOY_ENV))
if ($env:PROJECT_DIR) { $a += @('-Project', $env:PROJECT_DIR) }
& $pwsh -NoProfile -NonInteractive -File ci/blackengine-ci.ps1 @a
exit $LASTEXITCODE
`), { dependsOn: ['host-check'] }),
  ],
})
