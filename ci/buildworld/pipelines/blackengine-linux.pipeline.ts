import { definePipeline, parameter, step, stage } from '@buildworld/pipeline'

export default definePipeline({
  name: 'blackengine-linux',
  description: 'BlackEngine Linux x64 gate (no packaging)',
  artifacts: ['build/ci/**/*.json', 'build/ci/**/artifacts/**/*', 'build/ci/artifacts/*/*', 'build/ci/hot/*', 'build/ci/*/*.json', 'build/ci/*/artifacts/*/*', 'build/ci/*/hot/*'],
  timeoutSec: 5400,
  disableConcurrent: true,
  parameters: [
    parameter('LINUX_STAGE', 'choice', {
      choices: ['gate', 'check', 'test', 'agent', 'kiri', 'shader-lint', 'shader-probe', 'shader-verify', 'visual', 'hot', 'smoke'],
      default: 'gate',
      required: true,
      description: 'Linux 门禁阶段；gate = check + test + agent + shader-lint + visual',
    }),
    parameter('DEPLOY_ENV', 'choice', { choices: ['dev', 'staging', 'prod'], default: 'dev', required: true }),
    parameter('PROJECT_DIR', 'string', { default: '', description: '可选项目目录（相对仓库根）' }),
    parameter('JOBS', 'string', { default: '4', description: '测试并行度' }),
    parameter('REQUIRE_NATIVE_COVERAGE', 'boolean', { default: false, description: 'test 阶段要求 native 覆盖' }),
    parameter('REQUIRE_GPU', 'boolean', { default: false, description: 'shader-probe/shader-verify 无宿主后端时直接失败' }),
    parameter('BE_HOT_FULL', 'boolean', { default: false, description: 'hot 阶段追加 -IncludeLive -IncludeSchema（对应 BE_HOT_FULL=1）' }),
  ],
  stages: [
    stage('ci', step('wang-dispatch', 'bash', `
set -eu
compiler="$WANG_EXE"
test -f "$compiler"
exec "$compiler" run tools/be.wang -- ci run --stage-env LINUX_STAGE
`)),
  ],
})
