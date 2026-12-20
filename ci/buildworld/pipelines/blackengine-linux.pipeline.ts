// BlackEngine — Linux x64 门禁流水线（check / test / shader2d 诊断 / visual / hot 演练）。
// Linux 不作为打包发布目标：本流水线只跑跨平台门禁阶段，不调 pack/player 打包。
// 需 Linux x64 + pwsh 7.5+；shader-probe/shader-verify 与 hot 阶段另需对应宿主后端/Node。
import { definePipeline, parameter, step, stage } from '@buildworld/pipeline'

export default definePipeline({
  name: 'blackengine-linux',
  description: 'BlackEngine Linux x64 gate (no packaging)',
  artifacts: ['build/ci/*.json', 'build/ci/artifacts/*/*', 'build/ci/hot/*', 'build/ci/*/*.json', 'build/ci/*/artifacts/*/*', 'build/ci/*/hot/*'],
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
    stage('host-check', step('linux-pwsh', 'pwsh', `
$ErrorActionPreference = 'Stop'
$v = [version]$PSVersionTable.PSVersion
Write-Host "host=$([System.Runtime.InteropServices.RuntimeInformation]::OSDescription) arch=$([System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture)"
Write-Host "pwsh $($v.ToString())"
if (-not $IsLinux) { Write-Error 'Linux host required'; exit 1 }
if ($v -lt [version]'7.5') { Write-Error 'pwsh >= 7.5 required'; exit 1 }
`)),
    stage('ci', step('dispatcher', 'pwsh', `
$ErrorActionPreference = 'Stop'
$pwsh = if ([Environment]::ProcessPath) { [Environment]::ProcessPath } else { (Get-Process -Id $PID).Path }
if ($env:BE_HOT_FULL -eq 'true' -or $env:BE_HOT_FULL -eq '1') { $env:BE_HOT_FULL = '1' } else { $env:BE_HOT_FULL = '0' }
$a = @('run', '-Stage', $env:LINUX_STAGE, '-Env', $env:DEPLOY_ENV, '-Jobs', $env:JOBS)
if ($env:PROJECT_DIR) { $a += @('-Project', $env:PROJECT_DIR) }
if ($env:REQUIRE_NATIVE_COVERAGE -eq 'true' -and $env:LINUX_STAGE -eq 'test') { $a += '-RequireNativeCoverage' }
if ($env:REQUIRE_GPU -eq 'true' -and @('shader-probe', 'shader-verify') -contains $env:LINUX_STAGE) { $a += '-RequireGpu' }
& $pwsh -NoProfile -NonInteractive -File ci/blackengine-ci.ps1 @a
exit $LASTEXITCODE
`), { dependsOn: ['host-check'] }),
  ],
})
