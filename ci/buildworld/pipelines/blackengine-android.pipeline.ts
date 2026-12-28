import { definePipeline, parameter, step, stage } from '@buildworld/pipeline'

export default definePipeline({
  name: 'blackengine-android',
  description: 'BlackEngine Android APK/AAB pipeline',
  artifacts: ['build/ci/**/*.json', 'build/ci/**/artifacts/**/*', 'build/ci/artifacts/*/*', 'build/ci/hot/*', 'build/ci/*/*.json', 'build/ci/*/artifacts/*/*', 'build/ci/*/hot/*'],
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
    stage('ci', step('wang-dispatch', 'bash', `
set -eu
compiler="$WANG_EXE"
test -f "$compiler"
exec "$compiler" run tools/be.wang -- ci run --stage-env ANDROID_STAGE
`)),
  ],
})
