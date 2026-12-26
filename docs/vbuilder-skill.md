# vbuilder 默认技能与自动拉取

`vbuilder` 是纯 Wang 编写的独立 3D 建模工具仓库（自有维护的管道语言 **vbuilder-pipe**：`.vbuilder` 文件、显式 `|>` 阶段、可调式 trace/阶段截断、可验证 `check`/`verify`/确定性 `mesh_hash`；提供 CLI 与 GUI，目标是替代 Blender；产品与工作流参考 [`Bndrwe/bob`](https://github.com/Bndrwe/bob)，借鉴业内优秀 pipe 的易用设计，**不使用** Sculta-Pipe、`.pipe` 或 Bob-Pipe 的语言规范）。

- 主仓（公开）：`https://github.com/neko233-com/vbuilder`
- 镜像（公开）：`https://github.com/luodoctor/vbuilder`
- 默认本地位置：**BlackEngine 兄弟目录** `<BlackEngine>/../vbuilder`（独立 git checkout，非 submodule / worktree）。

## 默认 skill 在哪里

- 唯一源文件：`neko233-com/BlackEngine-agent-skills` 模块 `skills/vbuilder/SKILL.md`（BlackEngine 内已无重复副本；原 `skills/vbuilder/` 与 `.opencode/skills/vbuilder/` 已迁入该模块）。
- BlackEngine 内置快照：`skills/agent-skills/skills/vbuilder/SKILL.md`（随 Core/Full 桌面发行；缺兄弟模块 checkout 时离线可用）。
- 任意项目落地：`be skill import <project>`（默认写 `.agents/skills/vbuilder/SKILL.md` 与 `.opencode/skills/vbuilder/SKILL.md`）；`be skill materialize <project>` 为兼容别名；见 [官方 Agent Skills 模块](agent-skills.md)。
- 在线 `import`/`materialize` 选中 `vbuilder` 时仍先自动 ensure 兄弟仓 `../vbuilder`，输出 JSON 的 `ensure` 字段给出结果；`--offline` 跳过。

## 自动拉取行为

在线执行默认技能物化会自动拉取并缓存构建 `vbuilder`：

```powershell
# 导入默认技能到目标项目并自动拉取 ../vbuilder + 构建原生 CLI（materialize 为兼容别名）
pwsh -NoProfile -File ./tools/be.ps1 skill import <项目目录>

# 显式同步/拉取 ../vbuilder（fetch + 干净 main 分支 ff-only + 构建 + spec 冒烟）
pwsh -NoProfile -File ./tools/be.ps1 vbuilder ensure

# 只落地 skill 文件，不联网、不构建
pwsh -NoProfile -File ./tools/be.ps1 skill import <项目目录> --offline

# 直接调用 vbuilder CLI（默认不每次联网 fetch，直接使用已构建二进制）
pwsh -NoProfile -File ./tools/be.ps1 vbuilder spec
pwsh -NoProfile -File ./tools/be.ps1 vbuilder eval --json script.vbuilder
```

脚本也可直接调用并接收单行 JSON：

```powershell
pwsh -NoProfile -File ./tools/ensure-vbuilder.ps1 [-Action Ensure|Verify] [-RepoDir DIR] [-RepoUrl URL] [-Branch main] [-Offline] [-NoPull] [-NoBuild] [-Wang PATH]
```

返回 JSON `schema` 为 `blackengine.vbuilder-ensure/1`，字段：`action`（`cloned` / `pulled` / `current` / `existing`）、`repoDir`、`siblingOfEngine`、`remote`、`branch`、`commit`、`dirty`、`pulled`、`built`、`buildCached`、`binary`、`sha256`、`compilerSha256`、`smoke`、`note`。

### 安全边界（实测断言）

1. 默认路径严格为 BlackEngine 兄弟目录 `../vbuilder`；拒绝等于或嵌套在 EngineRoot 内部的路径。
2. 路径祖先含符号链接/reparse point 拒绝；`.git` 必须是真实目录（拒绝 worktree/submodule 的 `.git` 文件），且 `rev-parse --show-toplevel` 一致。
3. `origin` 归一化后必须等于 `RepoUrl`，否则报错（仅显式 `-AllowForeignOrigin` 放行）。用户拉取后本地自改、不跟随上游 Git 副本时，用 `-NoPull` 或直接调用已构建二进制（`be vbuilder ...` 默认不 fetch）；`origin` 不匹配可显式加 `-AllowForeignOrigin`，引擎不覆盖本地修改。
4. 脏工作区（已跟踪修改）只 `fetch` 不 `merge`，绝不 reset/clean 用户修改；当前分支不是目标分支时不切分支、不 pull；干净目标分支只执行 `merge --ff-only`。
5. 编译器统一由 `scripts/guard.ps1` 的 `Get-Wang` 解析当前 Wang Release；构建走 `Invoke-BeBuildBin` 内容寻址缓存，成功后以 `vbuilder spec` 冒烟。

## vbuilder-pipe 可调试与可验证闭环

- **规范单一来源**：语法、算子、内置断言与 JSON schema 以 `../vbuilder/docs/language-design.md` 和 `be.ps1 vbuilder spec` 输出为准（语言标识 `vbuilder-pipe`）。
- **可调试**：`trace` / `--trace` 输出每个 `|>` 阶段的输入输出规模、bbox、体积、水密状态、单阶段确定性 `mesh_hash` 与耗时；用 `--until-stage N` 或 `--stage N` 截断/隔离可疑阶段定位错误。
- **可验证**：脚本内写 `check` 断言；`verify <file.vbuilder> --json` 统一跑几何校验（有限坐标、退化三角形、开放边/水密）和全部 `check`，失败非零退出并给出错误码、`line L col C` 与 `hint`；同一脚本重复执行或 VM/native 切换时 `mesh_hash` 保持一致。
- 具体命令与 flag 名称以 `vbuilder spec` 当前输出为准，未实现的 flag 不会被静默忽略。

## 为什么不接进 `templates.ps1 Create`

`templates.ps1 -Action Create` 有公开契约“List/Create 不执行外部进程”。因此新建工程时通过模板 `AGENTS.md` 指引 Agent 运行 `be skill import <工程>`，或由默认技能被加载时按 SKILL.md 第 1 步执行 `ensure-vbuilder.ps1` 自动补齐仓库。

## 复验

```powershell
pwsh -NoProfile -File ./tools/test-vbuilder-skill.ps1
pwsh -NoProfile -File ./tools/test-desktop-distribution.ps1
pwsh -NoProfile -File ./tools/test-windows-release.ps1
pwsh -NoProfile -File ./tools/test-platform-modules.ps1
```

## 真实 GitHub 端到端复验（2026-12-23）

```powershell
pwsh -NoProfile -File ./tools/test-vbuilder-github-e2e.ps1
```

该脚本不触碰开发者正在使用的兄弟目录 `../vbuilder`，而是在同级正式父目录创建一次性隔离克隆和临时工程（测试结束自动清理，除非显式 `-KeepCheckout`），验证：在线 `Materialize` 自动从 `https://github.com/neko233-com/vbuilder.git` clone → native 构建 → `vbuilder spec` 冒烟 → skill 字节一致 → 二次 `Ensure` 增量缓存命中且工作区干净 → `eval`/`verify` 的确定性 `mesh_hash` 与 bbox → `trace --json --until-stage N --dump-dir` 阶段截断与中间 OBJ 导出 → 失败 `check` 的非零退出码与结构化 JSON → GLB 导出及 `inspect` 回读 → `vbuilder mcp` stdio NDJSON 冒烟。

2026-12-23 实测 `neko233-com/vbuilder` commit `710e9127eea26c23d7f30850ab2e9692e9237e9f`：9/9 步骤通过（首次在线克隆+构建+冒烟 5.01 s，二次缓存命中 2.85 s，示例 `mesh_hash` 两次一致 `2032579618`），原始结果保存在 `build/vbuilder-github-e2e-result.json`。同一公开提交干净克隆的 GUI `--capture` 亦实测通过。

公开镜像仓 `https://github.com/luodoctor/vbuilder` 同为 public，由 Linux 宿主用 GitHub Git Data REST API 镜像同步脚本定期对齐 `main`（镜像 commit message 记录源仓短 SHA）。

## GUI 实测补充（macOS arm64）

GUI 是独立原生二进制 `build/bin/vbuilder-gui`（`scripts/run-gui.ps1 -Build -Script examples/quad_plate.vbuilder -Capture out.bmp` 构建并拉起）。实测注意：窗口截图固定写 BMP 格式字节（即使扩展名写 `.png`），且截图路径需位于运行目录沙箱内（建议传相对路径如 `build/shot.bmp`）；截图在指定帧数后自动退出并返回 0。

## 跨平台实测矩阵（vbuilder `710e9127eea26c23d7f30850ab2e9692e9237e9f`，2026-12-23）

公开主仓 `neko233-com/vbuilder` 最新 `main` 为 `710e912`（含 `f490302` CSG 通孔收敛、跨平台与自动 zig cc 交叉包装器、`mesh_hash` 规范化角点哈希及 musl GUI 护栏）；`luodoctor/vbuilder` 镜像已同步（两仓 tree SHA 均为 `8ee63f84…`）。Linux 链接器修复已合入上游 Wang `main` `bd2822e5`（`patches/wang-linux-dlopen-dynamic.patch` 仅留作旧 Wang 回贴）。

| 项目 | macOS arm64（Mac mini，Apple M4） | Linux x86_64（Ubuntu 22.04 云主机） | Windows x86_64（POKO-WINDOWS-DE，RTX 5060） |
|---|---|---|---|
| 构建方式 | 本机 native AOT CLI+GUI（Wang `bd2822e5` 编译器 SHA `d8dd0df1…`） | macOS 交叉 `x86_64-unknown-linux-gnu`（动态 ELF）与 `linux`（静态 musl）；本机 native 对照编译 | macOS 交叉 `-Target windows -WithGui`（PE32+，免 MSVC） |
| 6 示例 `verify`（交叉/目标机直跑） | native 6/6 `ok=true` 无超时；`mug=321782107`、`quad_plate=1641224250`、`hex_nut=139328182`、`gear_mount=1660686843` | **交叉 gnu 与交叉 musl 全部 rc=0 无超时**（`flange` 分别 8.4 s / 10.8 s）；6/6 哈希与 Win64 交叉逐位一致 | **交叉 exe 6/6 rc=0 `ok=true`**（`flange` 5.6 s，`bracket=505606639`、`flange=1066192801`），MCP 2 条 JSON-RPC |
| `mesh_hash` 与跨编译器边界 | `mesh_hash` 哈希 1e-4 量化顶点集与绕序保持角点 9 元组，对顶点编号/面序/BSP 输出顺序不变；`prim.box(2,3,4)=20898613` | `bracket`/`flange` 跨编译器因 1e-4 边界舍入哈希不同（Linux native `1607360320`/`1505260139`），但 `tris`（1072/9334）、`volume`（`18802.453947`/`20988.406248`）、`b=0` 全平台一致 | `bracket`/`flange` 跨 Win64 与 Linux gnu/musl 交叉哈希一致（`505606639`/`1066192801`）；完整表见 vbuilder `docs/platforms.md` |
| GUI 运行与截图（native AOT 直跑） | Apple M4 OpenGL `--capture` 1280×840 BMP 通过 | **Mac 交叉 gnu GUI native AOT 在 Xvfb llvmpipe 直跑 exit 0**，1280×840 非全黑（均值 `0.160892`，cwd 内相对路径）；musl GUI 静态不可 dlopen X11，`build.ps1` 已拒绝 | **Win64 交叉 GUI exe 在主桌面 RTX 5060 直跑 exit 0**，1264×801（均值 `0.157807`） |
| BlackEngine 回归与拉取 | GitHub E2E 对 `710e912` **9/9 通过**，`test-vbuilder-skill.ps1` 16/16、`test-wang-resolver.ps1`、`test-desktop-distribution.ps1`、`test-windows-release.ps1`、`test-platform-modules.ps1`、`test-templates.ps1` 全过；skill 双份 SHA-256 `7d1e9a0e…` | `test-plugin-downloader.ps1`（Wang `bd2822e5` 补丁编译器）`ok:true`，`wang-fetch batch` SIGSEGV 已消除 | 本机原生编译仍 `[blocked]`（无 MSVC/MinGW、pwsh 7.6.x）；Win64 交叉产物真机 CLI/GUI/MCP 全绿 |

未决边界：`linux-arm64` 交叉静态 AArch64 ELF 已编译链接通过，但缺 arm64 Linux 真机且 VM 无 qemu-aarch64，目标机直跑 `[blocked]`；OpenSpec CLI 未安装，`openspec validate` 未跑。
