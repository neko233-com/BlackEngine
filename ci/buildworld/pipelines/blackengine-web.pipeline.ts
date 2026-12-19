// BlackEngine — Web（WebGPU 单目标）与微信/抖音小游戏导出。
// web* 阶段可在 Windows / Linux / macOS（pwsh 7.5+）执行；minigame 额外要求 Node 与 Emscripten(EMSDK 或 emcc)。
import { definePipeline, parameter, step, stage } from '@buildworld/pipeline'

export default definePipeline({
  name: 'blackengine-web',
  description: 'BlackEngine Web/web-mini-game pipeline',
  artifacts: ['build/ci/*.json', 'build/ci/artifacts/*/*', 'build/ci/hot/*', 'build/ci/*/*.json', 'build/ci/*/artifacts/*/*', 'build/ci/*/hot/*'],
  timeoutSec: 7200,
  disableConcurrent: true,
  parameters: [
    parameter('WEB_STAGE', 'choice', {
      choices: ['web-release', 'web', 'minigame', 'test', 'pack-release', 'check'],
      default: 'web-release',
      required: true,
      description: 'Web / 小游戏阶段',
    }),
    parameter('DEPLOY_ENV', 'choice', { choices: ['dev', 'staging', 'prod'], default: 'dev', required: true }),
    parameter('MINIGAME_PLATFORM', 'choice', { choices: ['wechat', 'douyin'], default: 'wechat', required: true, description: 'minigame 阶段目标平台' }),
    parameter('PROJECT_DIR', 'string', { default: '', description: '项目目录（minigame 阶段必填）' }),
    parameter('VERSION', 'string', { default: '', description: '可选版本号（pack 阶段）' }),
    parameter('JOBS', 'string', { default: '4', description: 'test 阶段并行度' }),
    parameter('UPDATE_URL', 'string', { default: '', description: '可选热更源 URL（Web 玩家）' }),
    parameter('PUBLIC_KEY', 'string', { default: '', description: '可选热更验签公钥（Web 玩家）' }),
  ],
  stages: [
    stage('host-check', step('web-host', 'pwsh', `
$ErrorActionPreference = 'Stop'
$v = [version]$PSVersionTable.PSVersion
Write-Host "host=$([System.Runtime.InteropServices.RuntimeInformation]::OSDescription) pwsh=$($v.ToString())"
if ($v -lt [version]'7.5') { Write-Error 'pwsh >= 7.5 required'; exit 1 }
if ($env:WEB_STAGE -eq 'minigame') {
  if (-not (Get-Command node -ErrorAction SilentlyContinue)) { Write-Error 'Node 22+ required for minigame export'; exit 1 }
  if (-not $env:EMSDK -and -not (Get-Command emcc -ErrorAction SilentlyContinue)) { Write-Error 'Emscripten (EMSDK or emcc) required for minigame export'; exit 1 }
}
`)),
    stage('ci', step('dispatcher', 'pwsh', `
$ErrorActionPreference = 'Stop'
$pwsh = if ([Environment]::ProcessPath) { [Environment]::ProcessPath } else { (Get-Process -Id $PID).Path }
$a = @('run', '-Stage', $env:WEB_STAGE, '-Env', $env:DEPLOY_ENV, '-Jobs', $env:JOBS)
if ($env:PROJECT_DIR) { $a += @('-Project', $env:PROJECT_DIR) }
if ($env:VERSION) { $a += @('-Version', $env:VERSION) }
if ($env:UPDATE_URL) { $a += @('-UpdateUrl', $env:UPDATE_URL) }
if ($env:PUBLIC_KEY) { $a += @('-PublicKey', $env:PUBLIC_KEY) }
if ($env:WEB_STAGE -eq 'minigame') { $a += @('-MiniGamePlatform', $env:MINIGAME_PLATFORM) }
& $pwsh -NoProfile -NonInteractive -File ci/blackengine-ci.ps1 @a
exit $LASTEXITCODE
`), { dependsOn: ['host-check'] }),
  ],
})
