# CI/CD（Jenkins 多平台 × 多环境）

> 口径：仓库**不**使用 GitHub Actions；流水线全部走 Jenkins（Pipeline script from SCM），但实际命令只写在 `ci/blackengine-ci.ps1`，Groovy 只做检出、环境选择、参数转发、归档与调度。
> 状态：`ci/blackengine-ci.ps1`、`ci/test-ci.ps1` 已在 Windows（pwsh 7.6.4）、macOS arm64（pwsh 7.7.1）与 Linux x64（pwsh 7.7.1）实跑通过（平台默认 `auto`，由 `scripts/platform.ps1` 解析当前主机）；本轮在 Linux x64 VM（pwsh 7.7.1）实跑 `ci/test-ci.ps1` 126 passed / 0 failed，并真实执行 `check`（`be.ps1 status`）与 `shader-lint`（`tools/shader2d.ps1 -Action lint`，离线契约 `lint ok=true errors=0 warnings=0`）两个阶段。`tools/verify-hot-update.ps1` 在 macOS arm64 与 Linux x64 实跑 4/4 通过（native 热更 13 passed、项目签名回环、BE4 套件、BEP1 95 拒绝矩阵）。Jenkinsfile 尚未在真实 Jenkins 控制器/agent 上实跑（下称 `[未实跑]`），只做了静态结构检查与 dispatcher 计划/干跑断言。

## 1. 目录

| 文件 | 用途 |
|---|---|
| `ci/blackengine-ci.ps1` | 唯一命令入口：`plan` / `run` / `doctor` / `self-test`。`-DryRun` 只解析步骤并写报告。 |
| `ci/test-ci.ps1` | 离线测试：计划展开、参数透传、dry-run、失败路径、报告字段、主机平台自适应、Jenkinsfile↔dispatcher 阶段名一致性静态审计（126 项断言）。 |
| `ci/jenkins/Jenkinsfile.common` | 公共门禁（gate/check/test/visual/render/pack/shader-*/hot/smoke，Windows/Linux/macOS 通用）。 |
| `ci/jenkins/Jenkinsfile.windows` | Windows x64 Player：`windows-release` = MSI + 源包 + 引擎 zip。 |
| `ci/jenkins/Jenkinsfile.android` | Android：`android-release` = APK（可选 AAB）+ 引擎 zip。 |
| `ci/jenkins/Jenkinsfile.ios` | iOS：源包；设置 `APPLE_TEAM_ID` 时在 macOS arm64 追加 `tools/ios/archive.ps1` 签名归档。 |
| `ci/jenkins/Jenkinsfile.web` | Web（WebGPU）；`minigame` 阶段导出微信/抖音小游戏。 |
| `ci/jenkins/Jenkinsfile.linux` | Linux x64 门禁：`gate` = check + test + shader-lint + visual；不调 pack/player 打包。 |
| `ci/jenkins/Jenkinsfile.hot-update` | 热更本地全流程验证（`tools/verify-hot-update.ps1`）。 |
| `ci/jenkins/Jenkinsfile.release` | 多平台并行调度器：按 `DEPLOY_ENV` 找到 `<JOB_PREFIX>-<平台>-<env>` 下游任务并转发 `VERSION`。 |

## 2. 环境与 Job 命名

每个环境（`dev` / `staging` / `prod`）各建一组 Jenkins Pipeline 任务，SCM 都指向本仓库，Script Path 指向对应 Jenkinsfile：

| 任务名 | Script Path | 建议 agent 标签 |
|---|---|---|
| `BlackEngine-windows-<env>` | `ci/jenkins/Jenkinsfile.windows` | `be-windows`（Windows x64 + pwsh ≥ 7.5） |
| `BlackEngine-android-<env>` | `ci/jenkins/Jenkinsfile.android` | `be-android`（Windows x64 + pwsh ≥ 7.5 + Android SDK/NDK + JDK） |
| `BlackEngine-ios-<env>` | `ci/jenkins/Jenkinsfile.ios` | `be-macos-arm64`（macOS arm64 + Xcode + pwsh ≥ 7.5） |
| `BlackEngine-web-<env>` | `ci/jenkins/Jenkinsfile.web` | `be-web`（pwsh ≥ 7.5；minigame 另需 Node 22+ 与 Emscripten） |
| `BlackEngine-linux-<env>` | `ci/jenkins/Jenkinsfile.linux` | `be-linux`（Linux x64 + pwsh ≥ 7.5；shader-probe/verify 另需宿主 GPU 后端） |
| `BlackEngine-hot-update-<env>` | `ci/jenkins/Jenkinsfile.hot-update` | `be-windows` |
| `BlackEngine-release-<env>` | `ci/jenkins/Jenkinsfile.release` | `built-in`（仅调度） |

`DEPLOY_ENV` 是每个 Jenkinsfile 的显式参数（`dev`/`staging`/`prod`），透传为 dispatcher `-Env`，写入 `ci-report-<stage>.json`；`JOB_PREFIX` 默认 `BlackEngine`，可按团队前缀覆盖。环境差异（更新源地址、公钥、版本号、签名文件）走 Jenkins 参数/凭据，不硬编码在仓库里。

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
| `test` | `scripts/test.ps1 -Jobs N [-RequireNativeCoverage]` | 解释器 + native 套件；`-RequireNativeCoverage` 要求 native 覆盖 |
| `visual` | `tools/be.ps1 verify-shots`（`src/tools/VerifyShots.wang`） | 截图视觉验证门禁 |
| `render` | `tools/be.ps1 render demo` | 跑 native 产物 |
| `pack` | `scripts/pack.ps1 [-Version V]` | 引擎 zip + SHA256SUMS（仅 Windows x64 host） |
| `windows` | `tools/player.ps1 windows -OutDir build/ci/artifacts/windows [...]` | MSI + 源包；`BE_VERIFY_INSTALL=1` 时追加 `-VerifyInstall` |
| `android` | `tools/player.ps1 android -OutDir build/ci/artifacts/android [...]` | `-AppBundle` 追加 AAB；`BE_KEYSTORE`/`BE_KEY_ALIAS` 存在时透传签名参数 |
| `ios` | `tools/player.ps1 ios -OutDir build/ci/artifacts/ios [...]` | Xcode 源包；签名归档由 Jenkinsfile 追加 stage 调 `tools/ios/archive.ps1` |
| `web` | `tools/player.ps1 web -OutDir build/ci/artifacts/web [...]` | WebGPU 单目标 |
| `minigame` | `tools/mini-game.ps1 -Platform wechat\|douyin -Project P -OutDir ...` | 必须传 `-Project` |
| `hot` | `tools/verify-hot-update.ps1 -OutDir build/ci/hot [-Project P]` | 热更本地全流程：native hot-reload 测试（HotReload 13 + EditorHotReload 10 + WanglibRuntime 9）、项目签名 HTTPS 回环（安装/篡改拒绝/升级/离线重建/错 applicationId 拒绝）、`tools/test-bundle.ps1`、`tools/test-project-signatures.ps1`；设 `BE_HOT_FULL=1` 追加 `-IncludeLive -IncludeSchema` 两个套件（Linux x64 实测 7/7 约 127s），默认保持 4 阶段 |
| `shader-lint` | `tools/shader2d.ps1 -Action lint` | 离线 shader2d 契约 lint（无 GPU/窗口）：内置 GLSL 契约与 diagnose CLI 静态检查 |
| `shader-probe` | `tools/shader2d.ps1 -Action probe [-RequireGpu]` | 实时 GLSL compile/link 探针：valid / broken-vertex / broken-fragment / varying-mismatch / offline-contract 五类用例；无宿主后端时输出 `gpu=unavailable`，`-RequireGpu` 时直接失败 |
| `shader-verify` | `tools/shader2d.ps1 -Action verify [-RequireGpu]` | 完整 shader2d 套件：10 VM + 10 native 单测、AOT diagnose lint/probe、16 像素图集校验 |
| `gate` | `check` + `test` + `shader-lint` + `visual` | 跨平台门禁（含 Linux agent），不含 Windows-only `pack` |
| `all` | `check` + `test` + `visual` + `pack` | Windows host 打包门禁 |
| `<平台>-release` | 平台 stage（仅 `windows-release` 追加 `pack`） | 发布用组合阶段 |
| `smoke` | 内置 PowerShell 打印 JSON | dispatcher 自测用 |

`-Platform auto`（默认）解析为当前主机平台（windows / macos / linux）；显式 `-Platform windows|macos|linux|ios|android|web` 保留为报告目标标签。`-UpdateUrl` / `-PublicKey` 对所有平台 stage 透传（目标脚本自行校验是否支持）。产物统一落在 `-OutDir`（默认 `build/ci`）下的 `artifacts/<平台>/`。

## 4. 报告与归档

每次 `run` 写一份 JSON（默认 `build/ci/ci-report-<stage>.json`），字段：

- `schema`=1、`command`（`run`/`dryRun`）、`stage`、`env`、`platform`（显式目标或 `auto` 解析后的当前主机）、`hostPlatform`、`project`、`jobs`、`version`
- `startedAt` / `finishedAt`（UTC ISO-8601）、`durationSec`
- `status`：`succeeded` / `failed` / `planned`
- `host`：pwsh 版本、OS 描述、架构、`isWindows/isMacOS/isLinux`
- `git`：`commit`、`branch`、`dirty`
- `steps[]`：`name`、`tool`、`arguments`、`command`、`status`、`exitCode`、`durationSec`
- `artifacts[]`：`artifacts/` 下文件（最多 200 个）的相对路径、大小（MB，2 位小数）、SHA-256

首个失败步骤立即中止，报告仍会落盘，进程退出码 1。Jenkinsfile 归档 `build/ci/**`。

## 5. 凭据与签名边界

- Android：`KEYSTORE_CREDENTIALS_ID`（Secret file → `BE_KEYSTORE`）、`KEY_ALIAS` 或 `KEY_ALIAS_CREDENTIALS_ID`（→ `BE_KEY_ALIAS`）由 Jenkins 凭据注入，不进仓库和报告。
- **已知限制**：`tools/pack-apk.wang.ps1` 与 `tools/android/build-tooling/bundle.ps1` 约定发布签名口令只能由交互终端输入，脚本不接收也不转发口令；无 TTY 的 Jenkins agent 请留空 `KEYSTORE_CREDENTIALS_ID` 走开发证书，或改在带交互终端/专用签名服务的构建机执行正式签名。此限制未在 CI 中绕过。
- iOS：`APPLE_TEAM_ID` 为空只出源包；非空才在 macOS arm64 agent 上调用 `tools/ios/archive.ps1`（本仓库尚未在 Mac 实跑，见 `docs/players.md`）。
- Web/小游戏：`tools/pack-web.ps1`、`tools/mini-game.ps1` 不登录、不上传；AppID 与认证信息走参数，不写入仓库。

## 6. 本地校验

```powershell
pwsh -NoProfile -File ci\test-ci.ps1          # 126 项断言，不触发重构建
pwsh -NoProfile -File ci\blackengine-ci.ps1 self-test
pwsh -NoProfile -File ci\blackengine-ci.ps1 run -Stage smoke -ReportPath build\ci\test-smoke.json
```

`ci/test-ci.ps1` 实测：126 passed, 0 failed（Linux x64 VM / pwsh 7.7.1，2026-12-19；历史记录：Windows / pwsh 7.6.4，macOS arm64、Linux x64 / pwsh 7.7.1）。本轮另在 Linux x64 VM 真实跑通 `check` 与 `shader-lint` 阶段；`test` / `visual` / `shader-probe` / `shader-verify` / `hot` 的真实执行仍按既有平台记录为准。
`tools/verify-hot-update.ps1` 实测：默认 4/4 passed；Linux x64 全量（`-IncludeLive -IncludeSchema`）7/7 passed（127.31s，2026-12-19）；macOS arm64 为既有 4/4 记录。

## 7. 未验证清单（不勾选）

- [ ] Jenkins 控制器实跑 `Jenkinsfile.common/windows/android/ios/web/linux/hot-update/release`（本机无 Jenkins 控制器；Groovy 只做了静态结构检查与 dispatcher plan/dry-run 断言）。
- [ ] Linux agent（`be-linux`）上 `Jenkinsfile.linux` 的 `gate` / `shader-probe` / `shader-verify` / `hot` 真实执行（本轮仅在 Linux x64 VM 跑通 dispatcher 的 `check` 与离线 `shader-lint`）。
- [ ] `Jenkinsfile.release` 的 `RUN_LINUX` 下游调度（`<JOB_PREFIX>-linux-<env>`）未在真实 Jenkins 验证。
- [ ] macOS arm64 agent 上的 `tools/ios/archive.ps1` 签名归档（`[未实跑]` 缺 Mac 构建环境）。
- [ ] Android 发布 keystore 在 Jenkins 中的非交互签名（受第 5 节交互终端限制，未实装）。
- [ ] Linux agent 上 `tools/player.ps1 web` 与 `tools/pack-web.ps1` 实跑（dispatcher 已跨平台，但 `pack-web` 仅本机 Windows 实跑过）。