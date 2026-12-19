// BlackEngine — iOS 源包 / 签名归档。ios* 阶段要求 macOS arm64 + pwsh 7.5+ + Xcode；
// 设置 APPLE_TEAM_ID 后追加 tools/ios/archive.ps1（真机签名归档，必须由持有证书的 macOS 构建机执行）。
import { definePipeline, parameter, step, stage } from '@buildworld/pipeline'

export default definePipeline({
  name: 'blackengine-ios',
  description: 'BlackEngine iOS source package / signed archive pipeline',
  artifacts: ['build/ci/*.json', 'build/ci/artifacts/*/*', 'build/ci/hot/*', 'build/ci/*/*.json', 'build/ci/*/artifacts/*/*', 'build/ci/*/hot/*'],
  timeoutSec: 10800,
  disableConcurrent: true,
  parameters: [
    parameter('IOS_STAGE', 'choice', {
      choices: ['ios-release', 'ios', 'test', 'pack-release', 'check'],
      default: 'ios-release',
      required: true,
      description: 'iOS 阶段',
    }),
    parameter('DEPLOY_ENV', 'choice', { choices: ['dev', 'staging', 'prod'], default: 'dev', required: true }),
    parameter('PROJECT_DIR', 'string', { default: '', description: '可选项目目录' }),
    parameter('VERSION', 'string', { default: '', description: '可选版本号（pack 阶段）' }),
    parameter('JOBS', 'string', { default: '4', description: 'test 阶段并行度' }),
    parameter('UPDATE_URL', 'string', { default: '', description: '可选热更源 URL' }),
    parameter('PUBLIC_KEY', 'string', { default: '', description: '可选热更验签公钥' }),
    parameter('APPLE_TEAM_ID', 'string', { default: '', description: '可选：10 位 Apple Team ID；空则只出源包不签名归档' }),
    parameter('IOS_EXPORT_OPTIONS_PLIST', 'string', { default: '', description: '可选：ExportOptions.plist 相对仓库根路径' }),
  ],
  stages: [
    stage('host-check', step('ios-host', 'pwsh', `
$ErrorActionPreference = 'Stop'
$v = [version]$PSVersionTable.PSVersion
Write-Host "host=$([System.Runtime.InteropServices.RuntimeInformation]::OSDescription) arch=$([System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture) pwsh=$($v.ToString())"
if ($v -lt [version]'7.5') { Write-Error 'pwsh >= 7.5 required'; exit 1 }
if ($env:IOS_STAGE.StartsWith('ios')) {
  if (-not $IsMacOS) { Write-Error 'iOS packaging requires a macOS arm64 host'; exit 1 }
  if ([System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne [System.Runtime.InteropServices.Architecture]::Arm64) { Write-Error 'iOS packaging requires arm64'; exit 1 }
  foreach ($cmd in @('xcodebuild', 'xcrun', 'plutil')) {
    if (-not (Get-Command $cmd -ErrorAction SilentlyContinue)) { Write-Error "Xcode tool missing: $cmd"; exit 1 }
  }
}
`)),
    stage('ci', step('dispatcher-and-archive', 'pwsh', `
$ErrorActionPreference = 'Stop'
$pwsh = if ([Environment]::ProcessPath) { [Environment]::ProcessPath } else { (Get-Process -Id $PID).Path }
$a = @('run', '-Stage', $env:IOS_STAGE, '-Env', $env:DEPLOY_ENV, '-Jobs', $env:JOBS)
if ($env:PROJECT_DIR) { $a += @('-Project', $env:PROJECT_DIR) }
if ($env:VERSION) { $a += @('-Version', $env:VERSION) }
if ($env:UPDATE_URL) { $a += @('-UpdateUrl', $env:UPDATE_URL) }
if ($env:PUBLIC_KEY) { $a += @('-PublicKey', $env:PUBLIC_KEY) }
& $pwsh -NoProfile -NonInteractive -File ci/blackengine-ci.ps1 @a
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
if (-not [string]::IsNullOrWhiteSpace($env:APPLE_TEAM_ID) -and $env:IOS_STAGE.StartsWith('ios')) {
  $arch = @('-Team', $env:APPLE_TEAM_ID)
  if ($env:IOS_EXPORT_OPTIONS_PLIST) { $arch += @('-ExportOptions', $env:IOS_EXPORT_OPTIONS_PLIST) }
  & $pwsh -NoProfile -NonInteractive -File tools/ios/archive.ps1 @arch
  exit $LASTEXITCODE
}
exit 0
`), { dependsOn: ['host-check'] }),
  ],
})
