import { definePipeline, parameter, step, stage } from '@buildworld/pipeline'

export default definePipeline({
  name: 'blackengine-web',
  description: 'BlackEngine Web/web-mini-game pipeline',
  artifacts: ['build/ci/**/*.json', 'build/ci/**/artifacts/**/*', 'build/ci/artifacts/*/*', 'build/ci/hot/*', 'build/ci/*/*.json', 'build/ci/*/artifacts/*/*', 'build/ci/*/hot/*'],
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
    stage('ci', step('wang-dispatch', 'bash', `
set -eu
compiler="$WANG_EXE"
test -f "$compiler"
exec "$compiler" run tools/be.wang -- ci run --stage-env WEB_STAGE
`)),
  ],
})
