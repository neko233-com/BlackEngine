// BlackEngine — Android Player（APK / 可选 AAB），需 Windows + pwsh 7.5+ + Android SDK/NDK + JDK。
// 发布签名：由 BuildWorld 项目/全局 secret 环境变量提供 BE_KEYSTORE（keystore 文件路径）与 BE_KEY_ALIAS；
// 流水线不接收/不转发口令，无 TTY 的构建默认走开发证书包。
import { definePipeline, parameter, step, stage } from '@buildworld/pipeline'

export default definePipeline({
  name: 'blackengine-android',
  description: 'BlackEngine Android APK/AAB pipeline',
  artifacts: ['build/ci/*.json', 'build/ci/artifacts/*/*', 'build/ci/hot/*', 'build/ci/*/*.json', 'build/ci/*/artifacts/*/*', 'build/ci/*/hot/*'],
  timeoutSec: 10800,
  disableConcurrent: true,
  parameters: [
    parameter('ANDROID_STAGE', 'choice', {
      choices: ['android-release', 'android', 'test', 'check'],
      default: 'android-release',
      required: true,
      description: 'Android 阶段',
    }),
    parameter('DEPLOY_ENV', 'choice', { choices: ['dev', 'staging', 'prod'], default: 'dev', required: true }),
    parameter('PROJECT_DIR', 'string', { default: '', description: '可选项目目录' }),
    parameter('VERSION', 'string', { default: '', description: '可选版本号（pack 阶段）' }),
    parameter('JOBS', 'string', { default: '4', description: 'test 阶段并行度' }),
    parameter('UPDATE_URL', 'string', { default: '', description: '可选热更源 URL' }),
    parameter('PUBLIC_KEY', 'string', { default: '', description: '可选热更验签公钥' }),
    parameter('APP_BUNDLE', 'boolean', { default: false, description: '同时产出 AAB（需 bundletool）' }),
    parameter('ANDROID_SDK', 'string', { default: '', description: '可选：覆盖 ANDROID_HOME' }),
    parameter('ANDROID_NDK', 'string', { default: '', description: '可选：覆盖 ANDROID_NDK_HOME' }),
    parameter('KEY_ALIAS', 'string', { default: '', description: '可选：keystore key alias（非机密，secret BE_KEY_ALIAS 优先）' }),
  ],
  stages: [
    stage('host-check', step('android-host', 'pwsh', `
$ErrorActionPreference = 'Stop'
$v = [version]$PSVersionTable.PSVersion
Write-Host "pwsh $($v.ToString())"
if (-not $IsWindows) { Write-Error 'Windows host required for Android packer'; exit 1 }
if ($v -lt [version]'7.5') { Write-Error 'pwsh >= 7.5 required'; exit 1 }
`)),
    stage('ci', step('dispatcher', 'pwsh', `
$ErrorActionPreference = 'Stop'
$pwsh = if ([Environment]::ProcessPath) { [Environment]::ProcessPath } else { (Get-Process -Id $PID).Path }
if ($env:ANDROID_SDK) { $env:ANDROID_HOME = $env:ANDROID_SDK }
if ($env:ANDROID_NDK) { $env:ANDROID_NDK_HOME = $env:ANDROID_NDK }
if ($env:KEY_ALIAS -and -not $env:BE_KEY_ALIAS) { $env:BE_KEY_ALIAS = $env:KEY_ALIAS }
$a = @('run', '-Stage', $env:ANDROID_STAGE, '-Env', $env:DEPLOY_ENV, '-Jobs', $env:JOBS)
if ($env:PROJECT_DIR) { $a += @('-Project', $env:PROJECT_DIR) }
if ($env:VERSION) { $a += @('-Version', $env:VERSION) }
if ($env:UPDATE_URL) { $a += @('-UpdateUrl', $env:UPDATE_URL) }
if ($env:PUBLIC_KEY) { $a += @('-PublicKey', $env:PUBLIC_KEY) }
if ($env:APP_BUNDLE -eq 'true') { $a += '-AppBundle' }
& $pwsh -NoProfile -NonInteractive -File ci/blackengine-ci.ps1 @a
exit $LASTEXITCODE
`), { dependsOn: ['host-check'] }),
  ],
})
