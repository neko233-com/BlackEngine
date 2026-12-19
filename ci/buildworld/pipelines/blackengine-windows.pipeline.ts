// BlackEngine — Windows x64 Player（MSI + 源包 + 引擎包），需 Windows + pwsh 7.5+。
import { definePipeline, parameter, step, stage } from '@buildworld/pipeline'

export default definePipeline({
  name: 'blackengine-windows',
  description: 'BlackEngine Windows x64 player/release pipeline',
  artifacts: ['build/ci/*.json', 'build/ci/artifacts/*/*', 'build/ci/hot/*', 'build/ci/*/*.json', 'build/ci/*/artifacts/*/*', 'build/ci/*/hot/*'],
  timeoutSec: 7200,
  disableConcurrent: true,
  parameters: [
    parameter('WINDOWS_STAGE', 'choice', {
      choices: ['windows-release', 'windows', 'pack-release', 'test', 'all', 'check', 'visual', 'render'],
      default: 'windows-release',
      required: true,
      description: 'Windows 阶段',
    }),
    parameter('DEPLOY_ENV', 'choice', { choices: ['dev', 'staging', 'prod'], default: 'dev', required: true }),
    parameter('PROJECT_DIR', 'string', { default: '', description: '可选项目目录（缺省打引擎默认场景）' }),
    parameter('VERSION', 'string', { default: '', description: '可选版本号（pack 阶段）' }),
    parameter('JOBS', 'string', { default: '4', description: '测试并行度' }),
    parameter('UPDATE_URL', 'string', { default: '', description: '可选热更源 URL（写入玩家）' }),
    parameter('PUBLIC_KEY', 'string', { default: '', description: '可选热更验签公钥（DER/base64）' }),
    parameter('VERIFY_INSTALL', 'boolean', { default: false, description: 'MSI 安装并卸载回读（需要本机可写 Program Files）' }),
  ],
  stages: [
    stage('host-check', step('windows-pwsh', 'pwsh', `
$ErrorActionPreference = 'Stop'
$v = [version]$PSVersionTable.PSVersion
Write-Host "pwsh $($v.ToString())"
if (-not $IsWindows) { Write-Error 'Windows host required'; exit 1 }
if ($v -lt [version]'7.5') { Write-Error 'pwsh >= 7.5 required'; exit 1 }
`)),
    stage('ci', step('dispatcher', 'pwsh', `
$ErrorActionPreference = 'Stop'
$pwsh = if ([Environment]::ProcessPath) { [Environment]::ProcessPath } else { (Get-Process -Id $PID).Path }
$a = @('run', '-Stage', $env:WINDOWS_STAGE, '-Env', $env:DEPLOY_ENV, '-Jobs', $env:JOBS)
if ($env:PROJECT_DIR) { $a += @('-Project', $env:PROJECT_DIR) }
if ($env:VERSION) { $a += @('-Version', $env:VERSION) }
if ($env:UPDATE_URL) { $a += @('-UpdateUrl', $env:UPDATE_URL) }
if ($env:PUBLIC_KEY) { $a += @('-PublicKey', $env:PUBLIC_KEY) }
if ($env:VERIFY_INSTALL -eq 'true' -and @('windows', 'windows-release') -contains $env:WINDOWS_STAGE) { $env:BE_VERIFY_INSTALL = '1' }
& $pwsh -NoProfile -NonInteractive -File ci/blackengine-ci.ps1 @a
exit $LASTEXITCODE
`), { dependsOn: ['host-check'] }),
  ],
})
