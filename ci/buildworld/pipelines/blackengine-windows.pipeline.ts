import { definePipeline, parameter, step, stage } from '@buildworld/pipeline'

export default definePipeline({
  name: 'blackengine-windows',
  description: 'BlackEngine Windows x64 player/release pipeline',
  artifacts: ['build/ci/**/*.json', 'build/ci/**/artifacts/**/*', 'build/ci/artifacts/*/*', 'build/ci/hot/*', 'build/ci/*/*.json', 'build/ci/*/artifacts/*/*', 'build/ci/*/hot/*'],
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
    stage('ci', step('wang-dispatch', 'bash', `
set -eu
compiler="$WANG_EXE"
test -f "$compiler"
exec "$compiler" run tools/be.wang -- ci run --stage-env WINDOWS_STAGE
`)),
  ],
})
