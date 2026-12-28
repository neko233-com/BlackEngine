import { definePipeline, parameter, step, stage } from '@buildworld/pipeline'

export default definePipeline({
  name: 'blackengine-ios',
  description: 'BlackEngine iOS source package / signed archive pipeline',
  artifacts: ['build/ci/**/*.json', 'build/ci/**/artifacts/**/*', 'build/ci/artifacts/*/*', 'build/ci/hot/*', 'build/ci/*/*.json', 'build/ci/*/artifacts/*/*', 'build/ci/*/hot/*'],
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
    stage('ci', step('wang-dispatch', 'bash', `
set -eu
compiler="$WANG_EXE"
test -f "$compiler"
exec "$compiler" run tools/be.wang -- ci run --stage-env IOS_STAGE
`)),
  ],
})
