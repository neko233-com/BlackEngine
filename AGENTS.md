# AGENTS.md —— BlackEngine

## 验证优先级（2026-12-22，适用于主 Agent 和全部子 Agent）

**全流程只做增量。先通过本批次全部相关 Headless（无窗口）检查，才允许做必要的视觉验证。** 下方各模块的命令清单按影响范围选用。只有用户本次明确要求全量时才跑全量。

**全链路统一用当前 Wang Release 编译器。** 源码开发默认从 `Get-Wang` 解析兄弟仓 `../wang/target/release/wang[.exe]`，显式 `-WangExe` / `WANG_EXE` 仅用于指定已核验的当前编译器，无效必须失败。禁止自行按 PATH、debug、历史目录、另一个工作树或缺少某个功能自动换编译器。修改 Wang 编译器或内嵌运行时后先在对应宿主增量重建 Release，记录实际二进制 SHA-256，再用同一份跑受影响的 VM、native、WBC 和工具。安装版使用随发行清单校验的编译器，升级时一起重建清单和预编译应用，不用外部覆盖绕过校验。可用 `pwsh -NoProfile -File ./scripts/test-wang-resolver.ps1` 检查选路。

## 用户长期规范（2026-12-19）

- **所有工具、小工具、脚本和代码全部用 Wang，不用 Python**；缺库先写 Wang 库再用。仅允许保留既有历史文件，不新增 `.py`。Shell 入口仍用 pwsh 7。
- **官方模块迁移**：兄弟目录 `../wang/libraries` 的官方库按缺失或变化项增量同步，迁到最新 Wang 语法（PascalCase API、`@Test`、括号条件、`.test.wang`）。按受影响功能累积 VM / native / AOT 验证证据，不能只验一个数字输出。
- **原生本机构建优先**：Windows / macOS / Linux 各自在宿主仓库当前目录原生编译、直接运行验收，不依赖 Kiri 或容器；Kiri 脚本仅作历史可选交叉目标工具，不再是默认验证路径。
- **超快编译、并行与 SIMD**：优先并行构建（`WANG_BUILD_JOBS`）、Cranelift fast-compile 路径优化、SSE2/NEON/AVX2 等真实 SIMD；性能改动必须记录前后实测。
- **三平台开发宿主（2026-12-20）**：Windows / macOS / Linux 都是正式开发宿主；在哪个宿主就在仓库当前目录原生编译/运行/验证（`scripts/build.ps1` 与 `Invoke-BeBuildBin` 默认走跨平台内容寻址增量缓存），不做历史备份、不用 Kiri。新增脚本、工具与平台相关代码必须跨三平台可运行。
- **100% 落地 PLAN 与最新引擎能力**，不保留 legacy 写法，不提前宣称完成。

## 0.1 Wang 语言位置与 AOT/WBC/Hybrid 执行规范（2026-12-21 裁决）

- **执行矩阵与热更红线**：主干为 `.wang → 解析/类型检查 → typed IR（语义、安全、优化、lowering）→ WBC/WangMeta`，再分 Full AOT、WBC 解释、Hybrid AOT+WBC 三类构建产物；typed IR 保留，WBC 是唯一可分发后端载体，三档共享数值、异常、GC、元数据、泛型和反射语义。开发热重载可使用受信本地 IR/源码与调试状态；线上热更只下发签名 WBC/元数据/资源并校验 target、WBC ABI、布局哈希、证书链和 anti-rollback，禁止 native slab、动态库或 JIT 映像；AOT 只进首发包或商店整包。iOS/iPadOS/macOS 线上热更必须纯解释执行，禁止 `PROT_EXEC`、下载代码 `dlopen` 和 JIT。跨运行时对象只经 `HandleTable`；布局哈希变化拒绝迁移。完整规范见 `../wang/docs/wbc-full-runtime-target.md` 与 `../wang/openspec/changes/reset-wanglib-wbc-v1/`。
- **版本裁决**：最终产品格式重置为唯一 `wanglib/1 = WBC 全语言二进制包`，目标 magic `WANGWBC1`；旧 `WANGLIB\x01` / `WANGLIB\x02` 仅作迁移期内部实现，闭合后删除。
- **Wang 语言一定在兄弟目录 `../wang`**：不存在就浅克隆 `git clone --depth 1 https://github.com/neko233-com/wang.git ../wang`（官方库用 `../wang/scripts/sync-libraries.sh` 浅克隆同步）；禁止把语言源码、Rust 编译器或运行时复制/嵌入 BlackEngine。
- **持续开发节奏**：不写「强制一小时」。单轮执行不足 10 分钟就继续做到至少 10 分钟；多任务连续推进，不做一个就停；每项须有验收标准和收敛条件。

## 新游戏语言

- 新游戏界面、提示、菜单、窗口标题和结算默认跟随系统 UI 语言。优先保留玩家明确设置。语言包需覆盖简体中文、繁体中文和英文，未支持的语言使用明确的回退策略。切换语言不得改变玩法状态。不要将界面文案写死为英文。

## 快速开发入口

- 开工运行 `pwsh -NoProfile -File ./tools/be.ps1 dev`，仅同步公开的 `neko233-com/BlackEngine` 默认分支 `main` 并按本地引擎改动选择测试。只同步用 `sync`。同步失败先看错误，不清理用户修改，不切分支。循环内不重复联网。
- 局部改动优先 `test 模块名:函数名子串`，编辑器纯单元用 `unit 单元名:函数名子串`。先用 `impact` 确认引擎影响范围。纯文档和脚本不触发引擎全量。详见[快速开发](docs/fast-dev.md)。
- 沿用 [.opencode/skills/caveman](.opencode/skills/caveman/SKILL.md) 精简沟通。先看一行 JSON，成功只报范围、耗时、结果，失败只取相关尾部。保留关键风险、实际未验证项与必要授权信息。
- [官方 Agent Skills 模块](docs/agent-skills.md)默认启用：`be skill list|ensure|materialize|import|update|check|verify`；技能源在公开仓 `neko233-com/BlackEngine-agent-skills`（兄弟目录 `../BlackEngine-agent-skills`），引擎内置快照 `skills/agent-skills/` 与 `tools/agent-skills-cli/src/`。改技能/规范先在模块仓修改并推送，再运行 `pwsh -NoProfile -File tools/sync-agent-skills.ps1` 与 `tools/test-agent-skills.ps1`；不要在引擎里复制第二份技能源。美术规范（`img_`/`bg_`/`icon_`、`ART_SPEC.md`+`art.spec.json`）与音频规范（`bgm_`/`voice_`/`sfx_` mp3、三张配置表、Demo 禁用合成音只用 id 占位）遵守模块内对应技能。
- 用户授权推送后，检查差异并提交本次文件，工作区干净时用 `pwsh -NoProfile -File ./tools/be.ps1 push`。该命令核验公开主仓和 `main`、正常推送并回读，不自动提交。

- 联机暂停见 OpenSpec `linked-tick-debugger`、接口 §4.66、docs/player-transport.md。只让 P1 控制放行；不能向两个窗口分别发送独立暂停。服务改动跑 `pwsh -NoProfile -File tools/test-sync.ps1 -HoldSoak`，玩家改动跑 test-sync-protocol、test-player-transport、test-sync-players（加 -Particles / -CustomDuo，2D 用 -Sprites）；与 editor/ 的 verify-network-duo.ps1 联调确认同 tick 及两席读回。

- 移动端后处理与导出见 OpenSpec native-mobile-post、[本地验收](docs/mobile-post-volume.md)及接口 §4.77。不得将测试探针或用户凭据打入常规包。iOS 源码交付、编译、签名、真机分开记。
- WebGPU 后处理见 OpenSpec webgpu-post-volume 和 [复验](docs/webgpu-web-validation.md#工程后处理)。浏览器与小游戏共享 minigame/runtime/post.js，请勿复制分叉。改动后另跑 tools/test-mini-game.ps1，再用 node minigame/tests/verify-post.mjs <本次 results.json> 对照两个平台、两条图集路径的 GPU 像素。
- 微信小游戏优先宿主可用的原生 Metal 接口，再尝试 WebGPU 和 WebGL2。不得把 WebGPU 的内部实现当作已取得原生 Metal 接口。抖音仍只允许 WebGPU。小游戏禁止降级为 WebView 或 HTML。见 docs/mini-games.md 与 OpenSpec native-minigame-webgpu。分别记录导出、模拟宿主、硬件读回、官方工具、真机结果。AppID 不是令牌，认证信息不得写入项目或导出包。

纯 Wang 游戏引擎。core + editor 双模块。本文件只写会改变行为的事实。

## 仓库与进程

- `neko233-com/BlackEngine` 保持公开（`PUBLIC`），fetch 和 push 的 `origin` 必须为完全相同的官方 HTTPS 地址，独立库 `neko233-com/wang-gui` 公开维护。两仓都直接在现有 `main` 开发，不建工作树。推送前分别核对远端、可见性与默认分支。GUI 发布只包含独立库文件，验收后发布新标签。BlackEngine 通过 Git 标签和锁文件升级，不维护 GUI 源码副本。
- Windows / macOS / Linux 三个开发宿主统一用 pwsh 7.7+，各自用本机 Wang 编译器原生构建。启动 Wang/warm、测试和编辑器时使用 `scripts/guard.ps1` 的 `Invoke-BeProcess`，指定期限，不按进程名批量终止；`Invoke-BeBuildBin` 默认复用通过哈希校验的增量构建产物（`-Force` 强制重编，`-NoCache` 绕过）。
- 仅清理本工作区有归属标记且已释放的临时目录。场景、用户素材和其他版本的发布包不得当作缓存清除。

## Shell 规范（2026-12-11）

- 所有命令、脚本、文档一律使用 **pwsh（PowerShell 7）**，不使用 Windows PowerShell 5.1 的 `powershell.exe`。
- 本机已实测 `pwsh 7.7.1`；Windows 缺失时安装：`winget install --id Microsoft.PowerShell --source winget`；macOS 可用 `brew install --cask powershell`。脚本统一用跨平台 `$IsWindows` / `$IsMacOS` / `$IsLinux`、`Join-Path`、`[IO.Path]` 与仓库相对路径，不写死盘符、反斜杠或系统临时目录。
- 调用脚本统一用 `pwsh -NoProfile -File ./path/script.ps1`；内联命令用 `pwsh -NoProfile -Command "..."`。

## 跨平台开发与三平台构建（2026-12-20 原生增量版）

- **默认路径：本机原生编译**。Windows、macOS、Linux 每个宿主直接在仓库当前目录用本机 Wang 编译器构建、实跑和验收；跨平台编译不再要求 Kiri，不做任何历史备份。同一份 Wang 源码、pwsh 工具与测试在任一宿主可开发、构建、验证。
- **增量安全编译**：`scripts/build.ps1`、`tools/be.ps1 build` 与 `Invoke-BeBuildBin` 默认启用内容寻址缓存，键覆盖编译器二进制哈希、宿主/目标、参数、`wang.toml`/`wang.lock` 和 `wang package-graph` 的全部本地模块内容；命中前重算产物 SHA-256，损坏/陈旧缓存自动丢弃重编，编译在私有 stage 完成并原子发布，缓存有界 LRU 清理。`be build -Force` 强制重编，`be build -NoCache` 绕过缓存。
- **快速命令**（在对应宿主当前仓库目录）：
```powershell
pwsh -NoProfile -File ./scripts/build.ps1
pwsh -NoProfile -File ./tools/be.ps1 build
pwsh -NoProfile -File ./scripts/test-build-cache.ps1
```
- **目标平台记账**：桌面三平台为 Windows x86_64、Linux x86_64、macOS（Darwin）；移动端、Web 与小游戏继续按各自文档分别记录。某平台未实测时写“未验证”，不得用另一平台结果替代。
- **历史交叉工具**：`tools/cross-windows.ps1`、`tools/cross-linux.ps1`、`scripts/verify-kiri.ps1` 保留为可选工具（仅在需要从非目标宿主生成异平台预览时显式使用），不作为日常构建或验收默认路径。
## OpenSpec

- [技能训练场](docs/skill-game.md)：只用 tools/new-skill-game.ps1 创建新工程，不改默认模板。玩法改动先跑 tools/test-skill-project.ps1，再分平台验证；131072 是同一套输入向量，不是装机次数。导出 ABI 在 Windows 运行不能记成 Apple 实机。

- [框架代码热更](docs/native-gameplay-reload.md)：读取项目与隔离副本的 reload-schema.ps1 时都传 -PackageRoot，禁止只比较 src/ 或跳过 stage-framework.ps1 校验。按文档运行监听、Windows GPU、编译竞态与 WebGPU 测试。仅可信本地预览，不向发布包添加代码加载器。
- [可选项目框架](docs/project-framework.md)：打包只转发显式安装的项目内 fw 源码；不要把业务扩展加进系统、默认模板或引擎清单。改暂存规则跑 tools/test-stage-framework.ps1 和 tools/test-framework-project.ps1，改代码预览边界跑 tools/test-reload-schema.ps1。
- 规格和变更统一使用 OpenSpec。先读 `openspec/config.yaml` 和对应变更的 `tasks.md`、`specs/<capability>/spec.md`。玩家分发：`openspec status --change native-players`。
- 新能力先用 `openspec new change <id>`，明确需求、设计、文件归属和验收。只对本次变更执行 `openspec validate <id> --strict --no-interactive` 和对应增量回归。未验证项不勾选，不提前归档。
- 只改参考场景时，按稳定 ID 编辑 `assets/player.scene.json` 的目标行，不读写生成代码或二进制；构建与热重载见 `docs/players.md`。
- [独立应用身份](docs/project-identity.md)：用 `pwsh -NoProfile -File tools/templates.ps1 -Action Info -Project <工程>` 读一行 JSON。player.settings.json 中的 applicationId 只在新建独立产品时确定，禁止猜测、按标题重算或在普通升级中更换。打包输出 dist/projects/<id>/<target>/。不要用版本相同来代替验证实际产品和资源。
- [Windows 联机双开](docs/test-sync.md)：只显式启用回环测试；独立模式默认不联网。脚本 tools/windows/test-sync-players.ps1 验证实际双进程；-CustomDuo 使用 examples/duo/Duo.wang（复制型工程代码，不是系统业务或独立入口），-Sprites 测 2D。协议拒绝路径跑 test-sync-protocol.ps1。
- [Windows 图形策略](docs/windows-graphics.md)：默认 WGL；`tools/player.ps1 windows -GraphicsBackend d3d12` 生成原生 EXE/MSI，`-ReadbackOnly` 另走静态诊断。呈现变更跑 `pwsh -NoProfile -File tools/windows/test-d3d12-player.ps1` 及 WGL 对照。设备恢复跑 tools/windows/test-d3d12-recovery.ps1；[输入到 GPU 回放](docs/windows-replay-matrix.md)按唯一输入统计，跨后端不重复计数。改后端选路跑 `pwsh -NoProfile -File tools/windows/test-graphics.ps1 -Hardware`，不允许把 `-ReadbackOnly` 当作安装验证或性能结论。
- [Android 离线 A/B](docs/android-code-preview.md)：先跑 `pwsh -NoProfile -File tools/android/test-code-preview.ps1 -Build`，再串行跑 verify-mumu-comparison.ps1 的 2D/3D 正反例。预览包名和输出目录专用，禁止覆盖正式项目；不把 APK 内预编译切换称为远程代码热更。
- [Android 分包](docs/android-app-bundle.md)：`tools/player.ps1 android -Project P -AppBundle` 导出 AAB，默认仍出 APK；`-Bundle` 只选择 BE4 资源更新。分包实装 `pwsh -NoProfile -File tools/android/test-app-bundle.ps1 -MuMu` 用临时项目 ID，不替换已装游戏。先读 summary.json。禁止把合成的 ARM64 设备描述说成真机。
- [项目签名](docs/project-signed-updates.md)：整组发布用 publish-bundle.ps1 -Project，单通道用 -ApplicationId。不要从远端清单选 ID 或回退无域验签。改动后跑 tools/test-project-signatures.ps1 和各端同密钥错投验证。
- [Live 设置](docs/live-game-settings.md)：GPU 工程的 game.settings.json 仅 speed、palette 参与整组热更。用 Editor --inspect game 的 revision 配合 --patch game --expect；只读摘要见 templates.ps1 -Action Info。改动后跑 tools/test-live-game-settings.ps1 -AppleExport。
- [BPK4 粒子热更](docs/live-particle-settings.md)：`publish-bundle.ps1 -Project` 对显式粒子配置（含停用）签发 BPK4，缺失才发 BPK3 并恢复烘焙值。无模块不得远程启用；2D 仅 Canvas。改动后按文档复验保留时钟、关闭与恢复、损坏候选和各端读回。别把磁盘提交当作 GPU 确认。
- 2D 受击见 OpenSpec demo-hit-flash，飘字见 damage-tween、battle-number-helper 与 [组件说明](docs/damage-game.md)。只在模板导出副本注入普通版状态。Arcade 读取经过哈希审查的独立 demo 源，禁止跳过哈希检查。图集 80–84 保留。修改后集中跑 test-hit-flash、test-sprites、test-stage-damage-prefab，以及 test-damage-game 的 -WindowsPlayer、-Arcade -WindowsPlayer、-TweenMatrix 和 -BattleMatrix；后两者只向临时测试工程注入展示，不是发行包。
- [GPU 游戏项目](docs/project-gameplay.md)：先看工程 blackengine.project.json 的 gameplay 与 src/gameplay.wang。demo2d 的 [GPU 精灵](docs/sprite-gameplay.md) 改 src/main.wang 和 src/gameplay.wang，定位夜间图集影响用 `pwsh -NoProfile -File tools/read-graph.ps1 -Graph <graph> -Impact dusk`。demo3d 定位绑定用 `pwsh -NoProfile -File tools/read-scene.ps1 <scene> -InspectActors`。运行项目传 `-Project`，不要用只含数据的 `-Graph` 代替。只执行可信源码；普通 Live 资源更改不重启，改代码要重新启动；另有显式受信任的代码预览。
- 模型示例先查 `pwsh -NoProfile -File tools/read-scene.ps1 assets/models.scene.json -InspectModels`。只改目标节点或引用的 GLB，不编辑生成的 BE2；模板、热重载和验收见 [静态模型](docs/static-models.md)。
- 行为示例先查 `pwsh -NoProfile -File tools/read-graph.ps1 assets/behavior.graph.json -Inspect`，再用 `pwsh -NoProfile -File tools/read-scene.ps1 assets/behavior.scene.json -StateId 20` 查看单个状态和入边。只改命中的行，复验见 `docs/player-behavior.md`。
- 多层材质示例先查 `pwsh -NoProfile -File tools/read-graph.ps1 assets/layers.graph.json -Inspect -AssetGroup main`。只编辑命中的节点、层表或调色板，复验见 `docs/material-layers.md`。
- 单图示例改资源先查 `pwsh -NoProfile -File tools/read-graph.ps1 assets/player.graph.json -Inspect -AssetGroup main`；反查影响用 `-Impact <id>`。只读、改命中的源文件。协议见 `openspec/changes/asset-graph/`，增量烘焙与预览见 `docs/asset-graph.md`。

## 关联工程

- [工程边界](docs/projects.md) 以同一公开主仓为准。`editor/` 是原生编辑器，`editor/wang.toml` 声明 `wang-gui` 的 Git 标签，`editor/wang.lock` 固定提交。首次或缺缓存时从仓根运行 `pwsh -NoProfile -File tools/prepare-gui.ps1`。日常构建通过 `Get-BeGuiRoot` 本地核验，禁止隐式下载、改用同级源码、手写其他语言 GUI 桥或使用 WebView。升级按[工作区指南](docs/unified-editor.md#升级编辑器-gui-依赖)核验标签和锁文件。开发验收只需编译、启动和测试。不要自动打包、安装或替换现有实例。
- 引擎源码与测试文件名是 PascalCase；锁定的 `wang-gui` 和编辑器 `editor/tests/headless/Backend.wang` 导出保持 snake_case。只同步受影响的 `editor/tools/stage-canvas.ps1`、`tools/test-wang-gui.ps1` 的 engineImports、`templates/sources/*.sha256` 与 `tools/templates.ps1` 的 manifest 引脚。优先选 `be unit`，仅编辑器基准路径受影响时运行 `pwsh -NoProfile -File ./editor/tests/editor_bench.ps1 -Headless`。编辑器完善按阶段提交/push，阶段与未验证项记在 `docs/editor-production.md` 和 OpenSpec。
- 2D 和 3D 模板在 templates/sources，使用 templates/catalog.json 和 SHA-256 校验，在受管临时副本执行 tools/test-templates.ps1。不要初始化外部子模块。
- [图标与尺寸](docs/creator.md)：源图 assets/branding/app.svg 或项目 assets/icon.svg。编辑源 SVG，不编辑 PNG / ICO。设备清单 templates/devices.json，非系统模拟器。PSD 先看 docs/psd.md；扩展字段先看 docs/inspector-library.md。

## 命令（本地 PowerShell + BuildWorld 流水线，无 GitHub Actions）

- CI 统一走 BuildWorld；BuildWorld 已跑通即验证其 Jenkins 支持/兼容能力，后续不再反复验证 BuildWorld，只保留必要运行验证入口。CI/CD 入口是 `ci/blackengine-ci.ps1`（plan/run/doctor/self-test，阶段定义见 `docs/ci-cd.md`）与 `ci/buildworld/pipelines/*.pipeline.ts`（BuildWorld 多平台 × dev/staging/prod，注册表 `ci/buildworld/projects.json` 共 24 个项目，`blackengine-release.pipeline.ts` 按 `RUN_*` 参数编排平台阶段）；校验/干跑用 `ci/buildworld/plan-buildworld.ps1`、`verify-buildworld.ps1`、`register-projects.ps1`，`ci/test-ci.ps1` 为离线静态/干跑断言（当前 221 项）。热更本地全流程验证用 `tools/verify-hot-update.ps1`。

- Windows 工具和编辑器按[发行说明](docs/windows-release.md)默认只出免安装 ZIP，MSI 开关默认关闭。日常验证用 `pack plan`、`pack plan msi` 和 `tools/test-windows-release.ps1`，不创建发行包、不安装。游戏 Player 独立发布。
- [Wang 素材库](docs/asset-library.md)、[UI 预设](docs/ui-presets.md)和[2D Shader](docs/shader2d.md)分别运行 tools/test-asset-library.ps1、tools/test-ui-presets.ps1 和 tools/test-shader2d.ps1。组合示例用 tools/preview-field-guide.ps1。资源导入不执行包代码，不向系统模板添加业务依赖。

```powershell
$be = ".\tools\be.ps1"

& $be editor                    # Windows 原生编辑器，选择 2D/3D 工程
& $be build-all                 # 引擎与编辑器联合构建
& $be editor smoke              # 仅在临时 2D/3D 工程启动并保存首帧
& $be maintain                  # 清理已过期的闲置工作目录
& $be status                    # 环境/能力面自检
& $be build                     # native AOT 构建 src\main.wang -> build\be
& $be dev                       # 开工同步和本地引擎增量检测
& $be test object_pool frame_anim:frame_pool
& $be unit tab_strip:drag_scroll docktree:group_merge
& $be render demo               # 跑产物（demo|editor|game|bench|shots）
& $be shots                     # 渲染参考帧到 build\shots
& $be pack                      # 出 dist\blackengine-<ver>-windows-x64.zip + SHA256SUMS
```

单文件调试：

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
Invoke-BeProcess $w @('check','src/main.wang') 60
Invoke-BeProcess $w @('run','src/DemoCube.wang') 120
Invoke-BeProcess $w @('build-bin','src/DemoCube.wang','--backend','native','--no-plugins','-o','build/demo-cube') 300
```

## 硬约束

- 引擎代码 100% Wang（`*.wang`）。仓库内禁止 C/C++/C#/Rust/go.mod。
- 接口冻结：`docs/interface-lock.md` 是并行车道的公共契约。改签名必须同一次改动里更新它。
- 每帧不要新建大对象：帧内缓冲预分配，图像/场景对象跨帧复用。
- 模拟是 `(state, dt)` 纯函数：禁止在 `step_*` 里读墙钟或随机源（确定性 `frame_hash` 是验收项）。
- 后端不支持必须显式报错，禁止静默降级（`platform: backend "x" not available in this build: ...`）。
- 本仓库是独立 Git 仓库，被 Wang 以 `git + tag` 依赖消费，**不得**做 wang 主仓库的 submodule。

## Wang 语法雷区（实测，踩过的）

- 无 `const` → 顶层 `let NAME: T = ...;`
- 无位运算 `^ & | << >>` → 用 `%` `/` `*` 或 `core/Png.wang` 的 `xor32`
- 无 `match` / `enum` / `trait` / `null`
- `(expr) as T` 不允许 → 先 `let n = ...; let i = n as int32;`
- List 索引 `int32`：`list.Get(i as int32)`；构造 `List.New()`；追加 `push`（无 `add`）
- `string` 无 `byte_at`；字符串字面量内不能转义引号 → 先绑局部变量
- 方法无接收者参数，`self` 隐式
- `@version("1")` 必须在全部 `import` 之后
- 相对导入按**当前文件目录**解析：`src/core/x.wang` 里写 `import "Png.wang" as png;`
- **AOT 不支持顶层 `var` 全局**；`let` 全局持有的可变对象/List 不跨调用持久化 → 状态用局部变量+参数传递，不要全局单例（踩过：全局 XOR 表 lazy 初始化在 native 下每次重建，640×360 PNG 直接挂死）

## 物理与模拟架构规范（2026-12-11）

- **定点优先**：物理权威状态（位置/速度/质量/惯性/碰撞流形/求解器）一律用 int64 定点（Q 格式）。float64 只允许出现在渲染插值、UI 显示或一次性诊断，不得参与模拟决策。禁止浮点取模等 AOT 不支持的运算。
- **tick 是唯一时间源**：模拟入口统一为 `Step(world, dt_ticks)` 纯函数，固定步长；不读墙钟、不读随机源。同一初始状态 + 同一 tick 序列必须得到同一 `frame_hash`。
- **网络三态**：从设计上同时支持帧同步（输入重放）、状态同步（快照 + 插值）与单机（帧同步的特例）。所有候选对、接触流形、事件队列必须按稳定 id/注册序排序；禁止依赖哈希遍历顺序。
- **可插拔 broadphase**：空间索引（四叉/八叉/SAP/BVH）必须作为可替换组件，候选对输出稳定且可与暴力 O(n²) 基线对照；对象规模增长靠显式 scratch 复用，不靠帧内大分配。
- **Editor 无运行预览**：不启动游戏也要能对物理世界 step / 回滚 / 画到 image.Image，让非程序人员用 PNG 与 frame_hash 做视觉验收。每个物理模块必须提供 tick 级 replay 测试与解释器/native 双端一致的 frame_hash。
- **0 GC 口径**：无顶层 `var` 全局；世界、求解器、索引、事件队列全部显式传参。循环引用是设计内泄漏，不允许把 `gc.collect` 作为解决方案。

## 帧率解耦与 NetSync 规范（2026-12-11）

- **渲染与物理必须解耦**：物理/服务端/回放走固定 tick；渲染跟随刷新率（60/120/144/240 Hz、可变、VSync、降分辨率）。渲染侧用 accumulator + alpha 在相邻物理快照间插值，禁止把可变帧 dt 喂进物理 Step。
- **按语义选 dt**：动画/UI/叙事/Tween/相机/脚本允许可变 dt；粒子/布料/流体/柔体可自适应步长（误差大切小步）；竞技同步/回放/服务端/单机物理必须固定 tick。混用时在类型或 API 名上区分 `dt_ticks` 与 `dt_seconds`，不得隐式转换。
- **NetSync 是一等可选库**：从设计上同时支持输入重放（帧同步）、状态快照 + 插值（状态同步）与单机；传输层抽象（loopback / 本机双实例 / 真实 socket）可替换，业务代码只依赖 tick、输入序列与 frame_hash。接入网络不得要求改玩法模拟代码。
- **编辑器双实例自检**：一台电脑可开两个 editor 实例做本机联机验证（server/client 或双 client + 本机 server），必须能用命令与截图证明两侧 tick/快照一致；这是 NetSync 的验收方式，不是可选项。

## 性能事实（本机 debug 构建实测，2026-12-10）

| 项目 | 数字 |
|---|---|
| native AOT 简单操作 | ~300 M ops/s |
| 解释器 | ~0.33 M ops/s（约 900× 慢，测试必须小规模） |
| `image.plot` | ~46 M px/s（640×360 一遍 5 ms） |
| PNG 编码 640×360 | 561 ms（stored DEFLATE，无压缩） |
| 3D 场景 640×360 | 39 ms/帧（32 三角、阴影 pass、53060 像素） |

以上是历史测量值。新游戏、模板和默认演示用 1920×1080 横屏原生画布。保留明确选择的设备尺寸和自定义设置，不用低分辨率最近邻放大代替目标分辨率渲染。除非用户指定，避免像素风。PNG 只给关键帧落盘。

## 验证纪律

- 新功能与修复优先采用 TDD。先定义调用入口和可观察的成功、失败条件，运行最小用例并记录预期失败，再写实现，复测该用例和受影响的边界。已有可重复失败可直接作为起点。纯文档不造测试。没有可执行前提时写明缺口，不将无法启动、空跑或跳过记为通过。

1. **选范围**。相对上次已验证的输入，按实际 diff、`be impact <变化文件>` 和直接依赖选择最小用例。脏工作区的无关改动不并入本批。未匹配时找直接调用方或补最小用例，不扩大至全量。纯文档只查差异和链接。
2. **先 Headless**。并行跑选中的静态检查、严格所有权、VM / native 无窗口单元、资源校验和确定性回放。用 `pwsh -NoProfile -File ./tools/be.ps1 test 模块:用例` 或 `unit 单元:用例` 精选。需要窗口、GPU 读回、截图或人工看图的检查统一留到下一阶段。任何相关 Headless 项失败、阻塞或还没跑完，禁止提前启动视觉验证。先修最小失败，只重测失败项和被修复影响的依赖。
3. **按需视觉**。主 Agent 汇总全部并行车道的 Headless 结果，相关项全绿且确有画面变化或 GPU 专属行为需要验证时，才合并安排一次受影响场景的最少关键帧。默认只用 Full HD（1920×1080 横屏）和一种帧率，不跑多分辨率或多帧率矩阵。保留切换能力。出图要留 PNG 并确认非全黑。标明实测客户区，不能据此推断显示器实际呈现。
4. **处处复用**。依赖解析、资源导入、构建、测试、OpenSpec、回放、截图和性能采样全部增量。复用已核验缓存及相同输入下已通过的证据。源码、依赖、资源、编译器、参数或环境变化时，只失效相关项。禁止按轮次、车道、提交或推送重复跑套件、清缓存重编、重复开窗或全量打包安装。视觉失败后也先回到相关 Headless，再复验失败场景。汇报新增、复用与未验范围。
- 任何"已支持"都要有可执行命令佐证；没跑过的写 `未验证`，缺能力的写 `[blocked] 原因`。

## 并行多 agent 开发

- 默认按并行车道推进：能拆成互相独立的任务就拆，尽量同时开多个子 agent（默认上限 30 个，以当前 harness 实际可开的数量为准）。
- 每个车道遵守“一文件一写者”：子 agent 只写自己车道拥有的文件；docs/interface-lock.md 是公共契约，改签名必须同一次改动里更新它。
- 子 agent 不提交、不 checkout/reset/clean；由整合者（主 agent）验证、合并、分阶段 commit/tag/push，并做远端回读确认。
- 每条车道返回增量 Headless 证据和需视觉确认的缺口。子 Agent 不各自开窗或重复跑共享用例，由主 Agent 去重并统一放行视觉阶段。
- 车道之间如有依赖，先按依赖顺序排队，其余车道继续并行，不允许空等。

- 测量玩法时读 docs/frame-budget.md。只对受信的 build/garden-v2 和 build/islands 显式运行 pwsh -NoProfile -File tools/measure-players.ps1 -MuMu（会安装并卸载独立测量包）；优先读 build/frame-runs/<id>/summary.json，不向 Agent 粘贴几千条逐帧数据。Windows、Android 和 Web 的时钟及内存口径不同，不排名比较。
- 修改 Wang 玩法热替换前先读 openspec/changes/native-gameplay-reload 和 docs/native-gameplay-reload.md。只在受信本地工程显式 -WatchCode；默认 Live、发行包和 BE4 均不分发或执行新代码。验证 tools/test-reload-schema.ps1、tools/test-game-snapshot.ps1 -Web、tools/test-code-watch.ps1 和平台 GPU 探针。Editor 独立仓的纯 Wang 入口用 verify-gameplay.ps1 -CodeLive（2D 加 -Sprites）。

## Agent 协作与交付

可独立任务必须并行派发子 Agent，先明确独占路径、输入输出与验收证据，公共接口先协商。每次获授权 push **之前**，主 Agent 汇总本仓及关联仓的 AGENTS.md、OpenSpec、README、测试入口与未验证边界；核对相对路径、版本、依赖方向、失败恢复和运行证据，清除失效指令、重复上下文与敏感信息。仅描述实测能力；没有授权不执行提交、打标签或推送。

编辑器从本仓 `editor/` 启动，双账号协议见根目录和 `editor/` 下的 OpenSpec；独立 Framework233-BlackEngine 是可复制的项目层代码，非内置。BlackEngine-demo-25D 消费框架、wang-gui 和引擎 Spine 包。

## 项目入口、编辑器边界和验证
- 新模板工程清单 scene 必须是 assets/main.scene，资产图默认 main 组须绑定此文件。用 tools/project-graph.ps1 在工程模式检查；不要将独立 -Graph 构建当作工程验收。旧工程不自动改写。主场景打包与变体、逐平台回读命令见 docs/projects.md。
- 父子关系见 OpenSpec scene-parent-transforms、接口 §4.71 与 [玩家文档](docs/players.md#父子变换)。源文件按连续先序保留局部变换，禁止把 `read-scene.ps1 -WorldSpace` 的烘焙结果写回。执行 `pwsh -NoProfile -File tools/test-scene-parents.ps1 -WebExport` 及 test-models、test-behavior、test-materials；独立 Web 资源回读不代表 GPU 或手机验证。
- 空物体见 OpenSpec scene-empty-transforms、接口 §4.72 与 [玩家文档](docs/players.md#空物体)。先解析整树世界位姿，再过滤 `mesh:"empty"`，不得补占位三角形或 ID 1 渲染默认值。跑 `pwsh -NoProfile -File tools/test-empty-transforms.ps1 -WebExport`、test-gameplay 和上述父子回归。
- 节点启用见 OpenSpec scene-active-state、接口 §4.73 与 [玩家文档](docs/players.md#层级启用状态)。源仅存布尔 `active`；统一在 read-scene 计算 `activeInHierarchy`。禁用不能跳过元数据校验或模型依赖追踪。跑 `pwsh -NoProfile -File tools/test-scene-active.ps1 -WebExport`、`node --test tools/model-import.test.mjs` 和上述回归。验证硬件浏览器须追加 [`-WebGPU`](docs/webgpu-web-validation.md#层级启用状态首帧对照)。
- ExtraUnityPlayBar 风格的业务命令是工程 Editor 扩展，不是系统功能。默认模板不复制演示命令。扩展源码与玩家 src/ 分离。变更 BEUI1 注册协议先核对 docs/interface-lock.md §4.70 与editor/docs/toolbar.md；引擎侧跑 `pwsh -NoProfile -File tools/test-editor-tool.ps1`，窗口交互由 Editor 另验。
- 几何与序列化参数样本看 docs/scene-matrix.md，设备启动、渲染和热更分别留证，不按参数次数统计端到端用例。
- [工程键盘映射](docs/player-keyboard.md) 对应 OpenSpec player-keyboard-bindings。键位顺序由 tools/keyboard-map.ps1 -Names 定义，变更时同步 Editor、Windows、Android 与 Web；先检查稀疏覆盖、同动作别名、失焦和重新构建校验，再按文档区分窗口输入、浏览器、模拟器与实体设备验证。
- [工程手柄映射](docs/player-gamepads.md) 对应 OpenSpec `project-gamepad-bindings`、接口 §4.65。先跑 `pwsh -NoProfile -File tools/test-gamepad-map.ps1 -Projects`，再跑所改平台默认与自定义两条路径。只将验证后的整数表传给宿主；手柄映射变化需重建预览，不改键盘或触控。不得把模拟输入、导出 ZIP 当作实体手柄、Apple 设备验证。
- Windows gameplay 粒子见 docs/player-particles.md：先跑 tools/test-particle-settings.ps1 和 tools/windows/test-player-particles.ps1；改动时钟、联机、重载或恢复要加跑各自的 -Particles 场景。DLL 与纯模拟预算编译只传 -GameplayOnly，勿把发射器状态写进存档。
- 粒子跨端：共享 Wang 包 packages/player-emitter 供同级 Editor 编译，移动端和 Web 的批次契约见 docs/interface-lock.md §4.68。改动后按 docs/player-particles.md 分开跑正式包检查、MuMu 读回、WebGPU 浏览器、iOS 导出与 Editor 预览/源码复建。不得把导出包当成 iOS 真机。
- Spine 4.3 见 docs/interface-lock.md §4.78 和 docs/spine43.md。修改 packages/spine43 或骨架采样后跑五组 Spine 解释器与 native 测试（含 spine_mesh_load、spine_mesh）、独立 25D 的 tests/rig.test.wang，以及同级 Editor 的 tests/rig_ui.ps1（默认与 -Mesh）与 MSI 源码复建。明确区分历史绝对关键帧与编辑器的相对初始姿态，不能静默切换。

## 编辑器生产化阶段记录（2026-12-18）

- 阶段 1 `0234b84`：PascalCase 重命名修复（stage-canvas、headless Backend 导出、editor_bench、test-wang-gui、player 生成代码、psd 校验、demo2d/demo3d 模板哈希与 pins）；工作集增长归因写入 docs/editor-production.md 与 editor/docs/editor-bench.md。
- 阶段 2 `1b5e512`：受保护本机草稿扩到画布/面板设计器（基线绑定自动恢复）与工作区内联未提交输入（文件菜单恢复）；`verify-headless.ps1` 测试映射修复。证据：tests/recovery_storage.ps1、verify-headless toolbar/canvas_draft/panel_draft。
- 阶段 3 `5e14d75` + `09df4ed`：场景上限 262144 字符 / 16384 节点（Source.MaxSceneChars/MaxSceneNodes），场景读取/草稿/历史预算 1/2/4 MiB，读场景节点上限 16384，Project 浏览扫描 16384/32768/2048/131072；文档与 OpenSpec 同步。
- 阶段 4 `bf474d6`：Project 面板选中带 .meta 的 GLB 后“应用”写入 `guid:<uuid>` 网格引用（Source.MeshEdit，走撤销与校验）。
- 未完成（不得视为已支持）：工作集增长未修复；素材/设备草稿与前台崩溃恢复未验；分区加载、持久增量索引、导入队列、缓存失效与整窗压测未做；可选媒体组件仍缺场景序列化/Inspector/跨端联调；Inspector 拖拽引用、运行时 GUID 嵌入、SceneStack 接入 Editor 未做；WGL 前台与整窗基准未重跑。
