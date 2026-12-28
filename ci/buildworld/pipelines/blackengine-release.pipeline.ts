import { definePipeline, parameter, step, stage } from '@buildworld/pipeline'

export default definePipeline({
  name: 'blackengine-release',
  description: 'BlackEngine multi-platform multi-environment release orchestrator',
  artifacts: ['build/ci/**/*.json', 'build/ci/**/artifacts/**/*', 'build/ci/artifacts/*/*', 'build/ci/hot/*', 'build/ci/*/*.json', 'build/ci/*/artifacts/*/*', 'build/ci/*/hot/*'],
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
    stage('ci', step('wang-dispatch', 'bash', `
set -eu
compiler="$WANG_EXE"
test -f "$compiler"
exec "$compiler" run tools/be.wang -- ci run --stage release
`)),
  ],
})
