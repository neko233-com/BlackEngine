// BlackEngine — 公共门禁流水线（Windows / Linux / macOS 通用，需 pwsh 7.5+）。
// 所有实际命令都在 ci/blackengine-ci.ps1，BuildWorld 只负责编排。
// 默认由 BuildWorld 内置 builtin 执行器在本机运行；不声明 agentRequirements。
import { definePipeline, parameter, step, stage } from '@buildworld/pipeline'

export default definePipeline({
  name: 'blackengine-common',
  description: 'BlackEngine cross-platform gate (check/test/visual/shader/hot/pack)',
  artifacts: ['build/ci/*.json', 'build/ci/artifacts/*/*', 'build/ci/hot/*', 'build/ci/*/*.json', 'build/ci/*/artifacts/*/*', 'build/ci/*/hot/*'],
  timeoutSec: 5400,
  disableConcurrent: true,
  parameters: [
    parameter('DEPLOY_ENV', 'choice', {
      choices: ['dev', 'staging', 'prod'],
      default: 'dev',
      required: true,
      description: '目标环境，透传 ci/blackengine-ci.ps1 -Env',
    }),
    parameter('STAGE', 'choice', {
      choices: ['gate', 'all', 'check', 'test', 'agent', 'kiri', 'visual', 'render', 'pack', 'shader-lint', 'shader-probe', 'shader-verify', 'hot', 'smoke'],
      default: 'gate',
      required: true,
      description: '执行阶段',
    }),
    parameter('PROJECT_DIR', 'string', { default: '', description: '可选项目目录（相对仓库根）' }),
    parameter('JOBS', 'string', { default: '4', description: '测试并行度' }),
    parameter('VERSION', 'string', { default: '', description: '可选版本号（pack 阶段）' }),
    parameter('REQUIRE_NATIVE_COVERAGE', 'boolean', { default: false, description: 'test 阶段要求 native 覆盖' }),
    parameter('REQUIRE_GPU', 'boolean', { default: false, description: 'shader-probe/shader-verify 无宿主后端时直接失败' }),
    parameter('BE_HOT_FULL', 'boolean', { default: false, description: 'hot 阶段追加 -IncludeLive -IncludeSchema（对应 BE_HOT_FULL=1）' }),
  ],
  stages: [
    stage('host-check', step('pwsh-version', 'pwsh', `
$ErrorActionPreference = 'Stop'
$v = [version]$PSVersionTable.PSVersion
Write-Host "host=$([System.Runtime.InteropServices.RuntimeInformation]::OSDescription) arch=$([System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture)"
Write-Host "pwsh $($v.ToString())"
if ($v -lt [version]'7.5') { Write-Error 'pwsh >= 7.5 required'; exit 1 }
`)),
    stage('ci', step('dispatcher', 'pwsh', `
$ErrorActionPreference = 'Stop'
$pwsh = if ([Environment]::ProcessPath) { [Environment]::ProcessPath } else { (Get-Process -Id $PID).Path }
if ($env:BE_HOT_FULL -eq 'true' -or $env:BE_HOT_FULL -eq '1') { $env:BE_HOT_FULL = '1' } else { $env:BE_HOT_FULL = '0' }
$a = @('run', '-Stage', $env:STAGE, '-Env', $env:DEPLOY_ENV, '-Jobs', $env:JOBS)
if ($env:PROJECT_DIR) { $a += @('-Project', $env:PROJECT_DIR) }
if ($env:VERSION) { $a += @('-Version', $env:VERSION) }
if ($env:REQUIRE_NATIVE_COVERAGE -eq 'true' -and $env:STAGE -eq 'test') { $a += '-RequireNativeCoverage' }
if ($env:REQUIRE_GPU -eq 'true' -and @('shader-probe', 'shader-verify') -contains $env:STAGE) { $a += '-RequireGpu' }
& $pwsh -NoProfile -NonInteractive -File ci/blackengine-ci.ps1 @a
exit $LASTEXITCODE
`), { dependsOn: ['host-check'] }),
  ],
})
