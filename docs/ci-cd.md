# CI/CD（BuildWorld 多平台 × 多环境）

> 口径：仓库**不**使用 GitHub Actions；CI/CD 全部走 [neko233-com/buildworld](https://github.com/neko233-com/buildworld)（Go 版 Jenkins）。流水线定义在 `ci/buildworld/pipelines/*.pipeline.ts`（BuildWorld 受限 TypeScript DSL，按数据解析、不执行 JS），实际命令只写在 `ci/blackengine-ci.ps1`，BuildWorld 负责检出、参数注入、阶段编排、日志与制品收集。
> CI 口径：CI 统一走 `neko233-com/buildworld`。BuildWorld 已实际跑通，即验证了它对 Jenkins 的支持/兼容能力；后续不再反复验证 BuildWorld，只保留必要的 BuildWorld 运行验证入口（`verify-buildworld.ps1`/`plan-buildworld.ps1`/`register-projects.ps1` 与 `ci/test-ci.ps1` 静态审计）。完整验证记录见 [`verification-audit.md`](verification-audit.md)。

## 1. 目录

| 文件 | 用途 |
|---|---|
| `ci/blackengine-ci.ps1` | 唯一命令入口：`plan` / `run` / `doctor` / `self-test`。`-DryRun` 只解析步骤并写报告。 |
| `ci/test-ci.ps1` | 离线测试：dispatcher 计划/参数透传/dry-run/失败路径/报告字段/主机平台自适应 + BuildWorld 配置静态审计、24 项目离线 dry-run plan、`verify-buildworld.ps1 -StaticOnly`（203 项断言）。 |
| `ci/buildworld/projects.json` | 24 个 BuildWorld 项目注册表：8 平台 × `dev`/`staging`/`prod`，每项声明 SCM 流水线路径与项目级 `DEPLOY_ENV`。 |
| `ci/buildworld/pipelines/blackengine-common.pipeline.ts` | 公共门禁（gate/check/test/agent/kiri/visual/render/pack/shader-*/hot/smoke，Windows/Linux/macOS 通用）；`kiri` 为 opt-in 容器验证，不在 gate。 |
| `ci/buildworld/pipelines/blackengine-windows.pipeline.ts` | Windows x64 Player：`windows-release` = Player + 引擎 ZIP + MSI + 合并校验摘要。 |
| `ci/buildworld/pipelines/blackengine-android.pipeline.ts` | Android：`android-release` = APK（可选 AAB）+ 引擎 zip。 |
| `ci/buildworld/pipelines/blackengine-ios.pipeline.ts` | iOS：源包；设置 `APPLE_TEAM_ID` 时在 macOS arm64 追加 `tools/ios/archive.ps1` 签名归档。 |
| `ci/buildworld/pipelines/blackengine-web.pipeline.ts` | Web（WebGPU）；`minigame` 阶段导出微信/抖音小游戏。 |
| `ci/buildworld/pipelines/blackengine-linux.pipeline.ts` | Linux x64 门禁：`gate` = check + test + agent + shader-lint + visual；不调 pack/player 打包。 |
| `ci/buildworld/pipelines/blackengine-hot-update.pipeline.ts` | 热更本地全流程验证（`tools/verify-hot-update.ps1`）。 |
| `ci/buildworld/pipelines/blackengine-release.pipeline.ts` | 多平台多环境发布编排器：单 build 内按 `RUN_*` 参数依次调用 dispatcher，未选中的平台阶段跳过。 |
| `ci/buildworld/register-projects.ps1` | 通过 BuildWorld HTTP API 创建/更新 24 个 SCM 项目、写入项目级 `DEPLOY_ENV` 并调用项目校验；`-PlanOnly` 只打印动作矩阵。 |
| `ci/buildworld/verify-buildworld.ps1` | 静态校验 registry/参数/默认阶段 + 可选调用真实 BuildWorld `POST /api/pipeline-validation` 校验全部 8 条流水线。 |
| `ci/buildworld/plan-buildworld.ps1` | 离线 BuildWorld dry-run plan：24 个项目默认阶段经 `ci/blackengine-ci.ps1 plan` 展开步骤名，不触发任何构建。 |
| `ci/buildworld/buildworld-common.ps1` | BuildWorld 登录/API 调用/registry 读取公共函数。 |

## 2. 项目与环境命名

`ci/buildworld/projects.json` 定义 `BlackEngine-<platform>-<env>`，共 `8 × 3 = 24` 个项目；SCM 均指向本仓库 `main`，`pipeline_format=typescript`、`pipeline_source_mode=scm`，`pipeline_scm_path` 指向对应 `.pipeline.ts`。`DEPLOY_ENV` 既是流水线 `choice` 参数（`dev`/`staging`/`prod`），也由 `register-projects.ps1` 写入项目级环境变量以固定该项目的环境。

| 平台 | 项目名 | Script Path | 默认阶段 | 宿主要求 |
|---|---|---|---|---|
| common | `BlackEngine-common-<env>` | `ci/buildworld/pipelines/blackengine-common.pipeline.ts` | `gate` | Windows / Linux / macOS + pwsh ≥ 7.5 |
| windows | `BlackEngine-windows-<env>` | `ci/buildworld/pipelines/blackengine-windows.pipeline.ts` | `windows-release` | Windows x64 + pwsh ≥ 7.5 |
| android | `BlackEngine-android-<env>` | `ci/buildworld/pipelines/blackengine-android.pipeline.ts` | `android-release` | Windows x64 + pwsh ≥ 7.5 + Android SDK/NDK + JDK |
| ios | `BlackEngine-ios-<env>` | `ci/buildworld/pipelines/blackengine-ios.pipeline.ts` | `ios-release` | macOS arm64 + Xcode + pwsh ≥ 7.5 |
| web | `BlackEngine-web-<env>` | `ci/buildworld/pipelines/blackengine-web.pipeline.ts` | `web-release` | pwsh ≥ 7.5；minigame 另需 Node 22+ 与 Emscripten |
| linux | `BlackEngine-linux-<env>` | `ci/buildworld/pipelines/blackengine-linux.pipeline.ts` | `gate` | Linux x64 + pwsh ≥ 7.5；shader-probe/verify 另需宿主 GPU 后端 |
| hot-update | `BlackEngine-hot-update-<env>` | `ci/buildworld/pipelines/blackengine-hot-update.pipeline.ts` | `hot` | pwsh ≥ 7.5 + Node 22+ |
| release | `BlackEngine-release-<env>` | `ci/buildworld/pipelines/blackengine-release.pipeline.ts` | `release`（编排器） | 与所选平台一致 |

BuildWorld 默认使用内置 `builtin` 执行器在本机运行，因此流水线**不声明** `agentRequirements`（避免被路由到未注册的分布式 Worker）；各平台流水线在 `host-check` 阶段用 PowerShell 校验宿主系统/架构/工具链（Linux 校验 `$IsLinux`、Windows 校验 `$IsWindows`、iOS 校验 macOS arm64 + Xcode 工具）。多平台真实远程 agent 调度属于 BuildWorld Worker 能力，本轮未配置也未实跑。

环境差异（更新源地址、公钥、版本号、签名文件）走 BuildWorld 参数或项目/全局环境变量/凭据，不硬编码在仓库里。

## 3. 阶段与命令

```powershell
pwsh -NoProfile -File ci\blackengine-ci.ps1 plan -Stage windows-release -Env staging -Project build/garden -Version 0.3.1
pwsh -NoProfile -File ci\blackengine-ci.ps1 run  -Stage test -Jobs 6 -RequireNativeCoverage
pwsh -NoProfile -File ci\blackengine-ci.ps1 run  -Stage windows -Project build/garden -UpdateUrl https://cdn.example/feed -PublicKey <der-base64>
pwsh -NoProfile -File ci\blackengine-ci.ps1 doctor
```

| Stage | 实际调用 | 说明 |
|---|---|---|
| `check` | `tools/be.ps1 status` | 环境/能力面自检 |
| `test` | `scripts/test.ps1 -Jobs N [-RequireNativeCoverage]` | 解释器 + native 套件；`-RequireNativeCoverage` 要求 native 覆盖。非 Windows 宿主自动跳过并报告标明 `host-only: Windows` 的 FFI/GPU 测试文件（不删测试；`-IncludeHostOnly` 可强制），隔离 suite 一并复制 `packages/` 整树与 `tests/fixtures` |
| `agent` | `scripts/test-agent.ps1` | 引擎 CLI 验收：`tools/be.ps1 agent` 实跑 `tools/resources/resource/stats/call/batch/pack`，写 `build/ci/agent-cli.json` |
| `kiri` | `scripts/verify-kiri.ps1 -Scope All -OutFile build/ci/kiri-verify.json` | opt-in Kiri 真实容器验证：preflight + pull/uname smoke + `ci/kiri/Dockerfile.linux-x86` 内跑 `agent` 阶段 + `ci/kiri/Dockerfile.windows-x86` 内 MinGW 交叉编译 `scripts/kiri/windows-smoke.wang` 并用 Wine 执行；宿主缺前提时 `status=blocked` 并 exit 1；不在 gate。已在 Mac mini Kiri 全量实跑通过，详见 `docs/kiri.md` |
| `visual` | `tools/be.ps1 verify-shots`（`src/tools/VerifyShots.wang`） | 截图视觉验证门禁 |
| `render` | `tools/be.ps1 render demo` | 跑 native 产物 |
| `pack` | `scripts/pack.ps1 [-Version V]` | 引擎 zip + SHA256SUMS（仅 Windows x64 host） |
| `windows` | `tools/player.ps1 windows -OutDir build/ci/artifacts/windows [...]` | MSI + 源包；`VERIFY_INSTALL=true` 时设置 `BE_VERIFY_INSTALL=1` 追加 `-VerifyInstall` |
| `android` | `tools/player.ps1 android -OutDir build/ci/artifacts/android [...]` | `APP_BUNDLE=true` 追加 AAB；`BE_KEYSTORE`/`BE_KEY_ALIAS` 存在时透传签名参数 |
| `ios` | `tools/player.ps1 ios -OutDir build/ci/artifacts/ios [...]` | Xcode 源包；`APPLE_TEAM_ID` 非空时同阶段追加 `tools/ios/archive.ps1` 签名归档 |
| `web` | `tools/player.ps1 web -OutDir build/ci/artifacts/web [...]` | WebGPU 单目标 |
| `minigame` | `tools/mini-game.ps1 -Platform wechat\|douyin -Project P -OutDir ...` | 必须传 `-Project` |
| `hot` | `tools/verify-hot-update.ps1 -OutDir build/ci/hot [-Project P]` | 热更本地全流程：native hot-reload 测试（HotReload 13 + EditorHotReload 10 + WanglibRuntime 9）、项目签名 HTTPS 回环、`tools/test-bundle.ps1`、`tools/test-project-signatures.ps1`；`BE_HOT_FULL=1`（BuildWorld 参数 `BE_HOT_FULL=true` 会映射为环境变量 `BE_HOT_FULL=1`）追加 `-IncludeLive -IncludeSchema` 两个套件（Linux x64 实测 7/7 约 127s），默认保持 4 阶段 |
| `shader-lint` | `tools/shader2d.ps1 -Action lint` | 离线 shader2d 契约 lint（无 GPU/窗口）：内置 GLSL 契约与 diagnose CLI 静态检查 |
| `shader-probe` | `tools/shader2d.ps1 -Action probe [-RequireGpu]` | 实时 GLSL compile/link 探针：valid / broken-vertex / broken-fragment / varying-mismatch / offline-contract 五类用例；无宿主后端时输出 `gpu=unavailable`，`-RequireGpu` 时直接失败 |
| `shader-verify` | `tools/shader2d.ps1 -Action verify [-RequireGpu]` | 完整 shader2d 套件：10 VM + 10 native 单测、AOT diagnose lint/probe、16 像素图集校验 |
| `gate` | `check` + `test` + `agent` + `shader-lint` + `visual` | 跨平台门禁（含 Linux agent），不含 Windows-only `pack` |
| `all` | `check` + `test` + `visual` + `pack` | Windows host 打包门禁 |
| `<平台>-release` | 平台 stage（仅 `windows-release` 追加 `pack`） | 发布用组合阶段 |
| `smoke` | 内置 PowerShell 打印 JSON | dispatcher 自测用 |

`-Platform auto`（默认）解析为当前主机平台（windows / macos / linux）；显式 `-Platform windows|macos|linux|ios|android|web` 保留为报告目标标签。`-UpdateUrl` / `-PublicKey` 对所有平台 stage 透传（目标脚本自行校验是否支持）。产物统一落在 `-OutDir`（默认 `build/ci`）下的 `artifacts/<平台>/`。

### BuildWorld 参数语义

| 参数 | 所在流水线 | 映射到 dispatcher |
|---|---|---|
| `DEPLOY_ENV` | 全部 | `-Env dev\|staging\|prod`（也写入 `ci-report-<stage>.json`） |
| `STAGE` / `WINDOWS_STAGE` / `ANDROID_STAGE` / `IOS_STAGE` / `WEB_STAGE` / `LINUX_STAGE` / `HOT_STAGE` | common / 各平台 / linux / hot-update | `-Stage <值>`；可选值均可在 `ci/blackengine-ci.ps1` 的 `$known` 中查到（`wechat`/`douyin` 为 `MINIGAME_PLATFORM` 枚举） |
| `BE_HOT_FULL`（bool） | common / linux / hot-update / release | `true` → 环境变量 `BE_HOT_FULL=1`，dispatcher 透传 `verify-hot-update.ps1 -IncludeLive -IncludeSchema` |
| `RUN_WINDOWS` / `RUN_ANDROID` / `RUN_IOS` / `RUN_WEB` / `RUN_HOT_UPDATE` / `RUN_LINUX`（bool） | release | 逐平台阶段入口判断；未选中打印 `SKIP ...` 并 exit 0；全 false 时 `validate-selection` 阶段失败 |
| `REQUIRE_NATIVE_COVERAGE` / `REQUIRE_GPU` | common / linux | 仅对应 `test` / `shader-probe|shader-verify` 追加 `-RequireNativeCoverage` / `-RequireGpu` |
| `VERIFY_INSTALL` | windows | 仅 `windows`/`windows-release` 设置 `BE_VERIFY_INSTALL=1` 追加 `-VerifyInstall` |
| `APP_BUNDLE` | android | 追加 `-AppBundle` |
| `MINIGAME_PLATFORM` | web | `minigame` 阶段追加 `-MiniGamePlatform wechat|douyin` |
| `APPLE_TEAM_ID` / `IOS_EXPORT_OPTIONS_PLIST` | ios | `ios*` 阶段追加 `tools/ios/archive.ps1 -Team <id> [-ExportOptions <plist>]` |
| `ANDROID_SDK` / `ANDROID_NDK` / `KEY_ALIAS` | android | 映射 `ANDROID_HOME` / `ANDROID_NDK_HOME` / `BE_KEY_ALIAS`（secret `BE_KEY_ALIAS` 优先） |
| `UPDATE_URL` / `PUBLIC_KEY` / `VERSION` / `PROJECT_DIR` / `JOBS` | 对应平台与 release | 追加 `-UpdateUrl` / `-PublicKey` / `-Version` / `-Project` / `-Jobs` |

BuildWorld 的 `stage.if` 只支持状态谓词（`success()`/`failure()`），不支持参数表达式；因此 `RUN_*` 等参数判断放在各步骤的 PowerShell 入口脚本中，语义与旧编排等价：未选中的平台直接跳过（exit 0），全部未选时报错退出。

## 4. 注册、校验与实跑

```powershell
# 1) 离线 dry-run：24 个项目默认阶段展开（不连服务、不跑构建）
pwsh -NoProfile -File ci\buildworld\plan-buildworld.ps1

# 2) 静态校验：registry/参数/默认阶段/legacy 移除检查
pwsh -NoProfile -File ci\buildworld\verify-buildworld.ps1 -StaticOnly

# 3) 真实 BuildWorld 校验：POST /api/pipeline-validation 逐条校验 8 条流水线
pwsh -NoProfile -File ci\buildworld\verify-buildworld.ps1 -ServerUrl http://127.0.0.1:8080

# 4) 注册项目（dry-run 动作矩阵 / 实际创建更新 + 写入 DEPLOY_ENV + 项目校验）
pwsh -NoProfile -File ci\buildworld\register-projects.ps1 -PlanOnly
pwsh -NoProfile -File ci\buildworld\register-projects.ps1 -ServerUrl http://127.0.0.1:8080
```

BuildWorld 服务端的流水线格式校验端点：`POST /api/pipeline-validation`（`{"source":"..."}`，返回 `format`/`stages`/`steps`/`parameters`/`valid`）；项目级校验：`POST /api/projects/{id}/validate`。BuildWorld 没有独立 CLI 的 validate/dry-run 子命令；离线干跑由 `plan-buildworld.ps1` 与 `ci/blackengine-ci.ps1 plan/-DryRun` 提供，配置格式由真实服务端 API 校验。

## 5. 报告与制品

每次 dispatcher `run` 写一份 JSON（默认 `build/ci/ci-report-<stage>.json`），字段：

- `schema`=1、`command`（`run`/`dryRun`）、`stage`、`env`、`platform`（显式目标或 `auto` 解析后的当前主机）、`hostPlatform`、`project`、`jobs`、`version`
- `startedAt` / `finishedAt`（UTC ISO-8601）、`durationSec`
- `status`：`succeeded` / `failed` / `planned`
- `host`：pwsh 版本、OS 描述、架构、`isWindows/isMacOS/isLinux`
- `git`：`commit`、`branch`、`dirty`
- `steps[]`：`name`、`tool`、`arguments`、`command`、`status`、`exitCode`、`durationSec`
- `artifacts[]`：`artifacts/` 下文件（最多 200 个）的相对路径、大小（MB，2 位小数）、SHA-256

首个失败步骤立即中止，报告仍会落盘，进程退出码 1。BuildWorld 流水线在 `definePipeline` 中声明 `artifacts: ['build/ci/*.json', 'build/ci/artifacts/*/*', 'build/ci/hot/*', 'build/ci/*/*.json', 'build/ci/*/artifacts/*/*', 'build/ci/*/hot/*']`，构建成功后由 BuildWorld 制品收集器归档；运行日志由 BuildWorld 按构建保存（默认保留最新 1,000,000 字符）。

## 6. 凭据与签名边界

- Android：`BE_KEYSTORE`（keystore 文件路径）、`BE_KEY_ALIAS` 由 BuildWorld 项目/全局 secret 环境变量注入（替代旧 Jenkins 凭据绑定），不进仓库和报告；非机密 `KEY_ALIAS` 参数仅在未提供 secret `BE_KEY_ALIAS` 时生效。
- **已知限制**：`tools/pack-apk.wang.ps1` 与 `tools/android/build-tooling/bundle.ps1` 约定发布签名口令只能由交互终端输入，脚本不接收也不转发口令；无 TTY 的 CI 构建请留空 `BE_KEYSTORE` 走开发证书，或改在带交互终端/专用签名服务的构建机执行正式签名。此限制未在 CI 中绕过。
- iOS：`APPLE_TEAM_ID` 为空只出源包；非空才在 macOS arm64 构建机调用 `tools/ios/archive.ps1`（本仓库尚未在 Mac 实跑，见 `docs/players.md`）。
- Web/小游戏：`tools/pack-web.ps1`、`tools/mini-game.ps1` 不登录、不上传；AppID 与认证信息走参数，不写入仓库。

## 7. Linux VM 实测记录（2026-12-20）

- BuildWorld 源码：浅克隆 `github.com/neko233-com/buildworld` 到 `/home/user/Projects/buildworld`；Go 1.26.0（工具链自动下载）真实构建 `bin/buildworld`（CLI）与 `bin/buildworld-server-smoke`（`-tags buildworld_smoke`，用于隔离端口）。
- 真实命令：`bin/buildworld --help`、`bin/buildworld version`（`buildworld dev`）；用 `BUILDWORLD_SMOKE_PORT=18765` 启动隔离服务端（独立 SQLite/工作区，不复用系统 8080），`GET /api/health`、`POST /api/auth/login` 可用。
- `verify-buildworld.ps1 -ServerUrl http://127.0.0.1:18765`：**108 checks / 0 failed**；真实 BuildWorld 校验 8/8 条流水线 `valid=true`（common/windows/android/ios/web/linux/hot-update 各 2 stages 2 steps，release 7 stages 7 steps）。
- `plan-buildworld.ps1`：24 项目 dry-run 全绿（`projects=24, failed=0`），含 3 个 release 编排器 7 阶段。
- `ci/test-ci.ps1`：**221 passed / 0 failed**（Linux x64 VM / pwsh 7.7.1，2026-12-20 复跑）。
- 真实 builtin 执行：`register-projects.ps1 -ServerUrl http://127.0.0.1:18765 -Platform linux -Env dev` 创建 `BlackEngine-linux-dev`（SCM 检出并 `POST /api/projects/{id}/validate` 返回 `validated=true, stages=2, steps=2`）；`POST /api/projects/1/builds` 传 `LINUX_STAGE=shader-lint, DEPLOY_ENV=dev` 后构建 **#7 成功**（1m6.88s）：`host-check`（`host=Ubuntu 22.04.5 LTS arch=X64 pwsh 7.7.1`）→ `ci/dispatcher`（`shader-lint`: `lint ok=true errors=0 warnings=0`，写入 `build/ci/ci-report-shader-lint.json`）→ `Saved 1 artifact(s)`。服务端运行前提：`PATH` 含 `pwsh`、`HOME` 含 `~/.wang` 包缓存（`packages/shader2d/examples/diagnose` 依赖 `wang-gui v0.3.3` git 包）。
- 全量注册演练：`register-projects.ps1 -ServerUrl ... -SkipValidate` 创建 24 个项目（23 created + 1 updated，重复执行幂等），每个项目写入项目级 `DEPLOY_ENV`；`BlackEngine-release-dev` 触发空选择（6 个 `RUN_*` 全 false）构建 **#8 按预期失败**在 `validate-selection`（中文报错“至少选择 RUN_WINDOWS / ... / RUN_LINUX 之一”），验证 release 编排参数门槛。
- 既有热更验证：`tools/verify-hot-update.ps1` Linux 全量（`-IncludeLive -IncludeSchema`）7/7 passed（127.31s，2026-12-19）；macOS arm64 为既有 4/4 记录。

## 8. 未验证清单（不勾选）

- [ ] 真实 Windows / macOS / Android / iOS 构建机上经 BuildWorld 调度执行对应平台流水线（外部真机环境项；本机仅有 Linux x64 VM；平台 host-check 与命令映射只做了静态/VM 校验）。
- [ ] BuildWorld 分布式 Worker 多平台调度（外部服务部署项；`agentRequirements` 与 worker 注册；本轮按 BuildWorld 默认 builtin 单机约定未配置）。
- [ ] 24 个项目在长期运行的 BuildWorld 生产实例上的 SCM 检出与 Webhook 触发（外部生产实例项；隔离 smoke 服务端一次性验证已完成，见 §7 与 `verification-audit.md` §4，不再重复跑）。
- [ ] `ios` 的 `tools/ios/archive.ps1` 签名归档（外部环境项：缺 Mac/Xcode）。
- [ ] Android 发布 keystore 在 BuildWorld secret 环境变量下的非交互签名（外部签名终端约束，脚本不接收口令；无 TTY 时用开发证书）。
- [ ] Linux 上 `tools/player.ps1 web` 与 `tools/pack-web.ps1` 实跑（外部 Web/Node 宿主项；dispatcher 已跨平台，`pack-web` 仅 Windows 实跑过）。
- [x] Kiri 容器内跨平台验证（Linux x86 `agent` 阶段 / Windows x86 MinGW+Wine）：Mac mini（macOS arm64，Kiri 0.3.3 Linux VM）全量实跑 `status=passed`；`buildworld` 仓已加 `Config.executor=kiri` executor adapter 并通过 Go 单测。详见 `docs/kiri.md`。
- [ ] 在 Linux 宿主（可写 cgroup2）上经 BuildWorld 服务端实跑 `kiri` stage（外部宿主权限项：云主机 VM 为只读 cgroup2 且嵌套 userns，Kiri 容器启动阻塞；已用 `-DryRun` 和 `ci/test-ci.ps1` 校验接线，Mac mini Kiri Linux VM 全量已有通过记录）。host-only Windows 测试替代与 wang-gui 审计见 `verification-audit.md`。
