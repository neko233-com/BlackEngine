import { definePipeline, parameter, step, stage } from '@buildworld/pipeline'

export default definePipeline({
  name: 'blackengine-hot-update',
  description: 'BlackEngine local signed hot-update verification',
  artifacts: ['build/ci/**/*.json', 'build/ci/**/artifacts/**/*', 'build/ci/artifacts/*/*', 'build/ci/hot/*', 'build/ci/*/*.json', 'build/ci/*/artifacts/*/*', 'build/ci/*/hot/*'],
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
    stage('ci', step('wang-dispatch', 'bash', `
set -eu
compiler="$WANG_EXE"
test -f "$compiler"
exec "$compiler" run tools/be.wang -- ci run --stage-env HOT_STAGE
`)),
  ],
})
