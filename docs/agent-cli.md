# Agent 接口：引擎 CLI + 内置工具面 + skills

实现：`src/tools/ToolRegistry.wang`（内置工具注册表/执行器接口）、`src/editor/EditorTools.wang`（编辑器工具与执行器）、`src/agent/ContextPack.wang`（确定性上下文包）、`src/AgentCli.wang`（唯一引擎 CLI 入口）、`scripts/test-agent.ps1`（CLI 验收）。状态口径见 `docs/unity-parity.md`。

## 1. 架构：引擎内置能力，统一走 CLI

参考 Unity 的 CLI/Editor 集成路线：自动化只有一个入口，直接在引擎进程/编辑器会话里执行工具。

- 引擎拥有**注册表 + 执行器**：`ToolRegistry` 声明工具 schema，`ToolExecutor` 动态派发到真实 `EditorState`。
- AI / 编辑器自动化统一走 `src/AgentCli.wang`（本地脚本用 `tools/be.ps1 agent ...` 包装）。
- 仓库**不再包含独立 MCP server 进程、NDJSON 传输、JSON-RPC 信封或相关文档/测试**；`batch` 在同一个 `EditorState` 上连续执行多个工具调用，覆盖原来的多请求会话能力。
- Wang 没有函数指针，但有 `interface` 动态派发，工具面是纯数据、无时钟/随机、可确定性测试。

## 2. 引擎 CLI

```bash
"$WANG_EXE" run src/AgentCli.wang -- tools
"$WANG_EXE" run src/AgentCli.wang -- resources
"$WANG_EXE" run src/AgentCli.wang -- resource blackengine://scene
"$WANG_EXE" run src/AgentCli.wang -- stats
"$WANG_EXE" run src/AgentCli.wang -- call editor.scene.list
"$WANG_EXE" run src/AgentCli.wang -- call editor.select '{"id":1}'
"$WANG_EXE" run src/AgentCli.wang -- batch '[{"tool":"editor.entity.add","args":{}},{"tool":"editor.stats","args":{}}]'
"$WANG_EXE" run src/AgentCli.wang -- pack        # 上下文包 JSON
"$WANG_EXE" run src/AgentCli.wang -- pack text   # 上下文包纯文本
"$WANG_EXE" run src/AgentCli.wang -- wanglib     # 自动装载状态 JSON
"$WANG_EXE" run src/AgentCli.wang -- wanglib whm tests/fixtures/wanglib-e2e/wyabi_probe.whm
"$WANG_EXE" run src/AgentCli.wang -- wanglib probe tests/fixtures/wanglib-e2e/wyabi_probe.whm 77
```

PowerShell 包装：`pwsh -NoProfile -File tools/be.ps1 agent tools`（其余参数原样透传）。

行为约定：

- `tools` / `resources` 返回单个 JSON 对象（`{"tools":[...]}` / `{"resources":[...]}`），按注册顺序，无 JSON-RPC 信封。
- `call <tool> [json-args]` 直接返回执行器结果；未知工具或非对象参数返回 `{"ok":false,"error":"..."}`，不进入执行器。
- `batch <json-array>` 依次执行 `{"tool":"...","args":{...}}`，返回结果 JSON 数组；同一批次共享一个 `EditorState`。
- `resource <uri>` 经 `ResourceReader` 读取实时内容，返回 `{"ok":true,"uri","mimeType","text"}`。
- `stats` 输出 `tools=<n> calls=<n> rejected=<n>`；`pack text` 与 usage 为纯文本。
- 启动时 `src/runtime/WanglibHost.wang` 的 `AutoLoadFromEnv()` 自动装载可选 `.whm`/`.wanglib` sidecar（`BE_WHM`/`BE_WANGLIB` 优先）并把 DirectNative/ToNative 绑定到宿主 `NativeCallout`；`wanglib` 子命令：默认返回状态 JSON，`whm <path>`/`lib <path>` 重置并装载，`callout <value>` 重绑宿主回调，`probe <whm> <value>` 一次完成装载+回调+经真实运行时分派调用首个 native 入口，`invoke-native` 调当前宿主已加载入口。
- 输出为单行 `Json.Stringify`（键排序），可逐字节断言；纯入口 `CliRun(args) -> string` 可被测试直接调用，`main` 只负责打印。

## 3. 编辑器工具（共 18 个）

| 工具 | 参数 | 作用 |
|---|---|---|
| `editor.scene.list` | — | 全部实体 id/name/visible/position |
| `editor.stats` | — | 选中、模式、实体数、组件统计、gizmo 模式 |
| `editor.entity.get` | `id:int` | 单个实体完整 transform/material |
| `editor.select` | `id:int` | 选中（真实修改编辑器状态） |
| `editor.move` | `dx,dy,dz:number` | 移动选中实体（编辑器吸附生效） |
| `editor.entity.add` | — | 添加 Cube 并选中（可撤销） |
| `editor.entity.delete` | `id:int` | 按 id 删除实体（可撤销） |
| `editor.entity.duplicate` | — | 复制选中实体并选中副本 |
| `editor.color.set` | `r,g,b:int` | 设置选中实体 albedo |
| `editor.play.toggle` | — | 进入/退出 Play 模式（退出恢复基线） |
| `editor.gizmo.set` | `mode:string` | 切换 gizmo：translate/rotate/scale |
| `editor.save` | `path:string` | 保存当前场景文档 |
| `editor.undo` | — | 撤销最近一条记录的编辑器动作（返回 `undone`） |
| `editor.redo` | — | 重做最近被撤销的动作（返回 `redone`） |
| `editor.snap.toggle` | — | 切换网格吸附；返回新的 `snap` 状态与 `step` |
| `editor.step` | — | Play 模式下一帧步进；Edit 模式下无动作 |
| `editor.load` | `path:string` | 从文件加载场景文档（清空历史） |
| `editor.prefab.compose` | `name, gameObjects, offset?, dryRun?` | 预检或一次放置多物件 Prefab，返回 ID 映射 |

### 拼装 Prefab

从仓库根目录运行。下面的同一个 batch 新建两张牌，撤销后重做，再读回第二张牌。

```powershell
$plan = Get-Content examples/agent/Hand.json -Raw
pwsh -NoProfile -File ./tools/be.ps1 agent batch $plan
```

`gameObjects` 有 1 至 128 项，每项必须有唯一的整数 `localId`（1 至 1000000）、`name` 和 `mesh`（cube、plane、pyramid）。Prefab 和物件名称为 1 至 64 个 ASCII 字母、数字、下划线或连字符。可选 Transform 字段 `position`、`rotation`（弧度）、`scale` 都是 [x,y,z]，每轴绝对值至多 100000，缩放至少 0.000001。默认原点、无旋转、单位缩放。可设 `visible` 和整数 `albedo`（0 至 16777215 的 RGB）。整体 `offset` 只平移，不旋转或缩放。

在编辑模式用 `dryRun=true` 预览映射。预检不占用 ID。实际放置时选中首项，整组只需撤销一次。非法输入不改场景，每个 batch 调用独立返回成功或失败。场景保存的是展开后的普通物件，后续没有原模板链接。

资源 2 个：`blackengine://scene`（实时场景 YAML）、`blackengine://editor/stats`（选中/模式/实体数 JSON）。

## 4. 上下文包（ContextPack）

`src/agent/ContextPack.wang`：把工具面 + 编辑器现场拍成确定性快照，agent 一次读取即可拿到上下文。

- `PackNew(registry)`：`schema=1`、server 信息、tools、resources、editor=null、counts。
- `PackWithEditor(registry, state)`：叠加编辑器摘要（mode/selected/snap/snapStep/gizmo + 每实体 id/name/visible/position）。
- `PackText(pack)`：同一快照的纯文本渲染，可直接嵌入 prompt/控制台。

确定性约束：不读墙钟、不读随机源、不做文件 IO；同一 registry/state 两次构建字节一致，顺序即注册顺序。

## 5. BuildWorld / CI 阶段

- 调度器：`pwsh -NoProfile -File ci/blackengine-ci.ps1 run -Stage agent`（`plan -Stage agent` 可预览）。
- BuildWorld `blackengine-common` / `blackengine-linux` 流水线 `STAGE`/`LINUX_STAGE` 可选 `agent`；`gate` 阶段包含 `agent`。
- 验收脚本 `scripts/test-agent.ps1`：通过 `tools/be.ps1 agent ...` 实跑 `tools` / `resources` / `resource` / `call` / `batch` / `pack` 并断言 JSON 字段与 `EditorState` 持久化。
- 轻量单元测试：`tests/ToolRegistry.test.wang`、`tests/EditorTools.test.wang`、`tests/ContextPack.test.wang`、`tests/AgentCli.test.wang`（VM + `--native`）。

## 6. 验收

| 项 | 状态 | 证据 |
|---|---|---|
| 注册表注册/去重/注销/顺序/schema | done | `tests/ToolRegistry.test.wang`（VM + native） |
| `CallTool` 派发 / 未知工具 / 非法参数拒绝 / 计数 | done | 同上 |
| 资源注册/列表/读取/未知资源 | done | 同上 + `tests/EditorTools.test.wang` |
| 编辑器 18 工具 + 真实状态修改 | done | `tests/EditorTools.test.wang`（VM + native） |
| 编辑器 CLI：tools/resources/resource/stats/call/batch/pack/usage | done | `tests/AgentCli.test.wang`（VM + native）+ `scripts/test-agent.ps1` |
| 上下文包确定性 | done | `tests/ContextPack.test.wang`（VM + native） |
| AOT 独立入口 | done | `wang build-bin src/AgentCli.wang --no-plugins`（Linux x64） |
| BuildWorld `agent` 阶段 | done | `ci/test-ci.ps1` 静态审计 + `ci/blackengine-ci.ps1 run -Stage agent` |
| Windows / macOS / ARM 真机复跑 | planned | 当前只在 Linux x64 实测 |

### 6.1 Linux x64 实测记录

环境：Linux x86_64，`WANG_EXE=/home/user/Projects/wang/target/release/wang`（wang 1.0.0，含 AOT stdin 修复），`DISPLAY=:99.0`，PATH 含 `/home/user/tools/pwsh`。

```bash
"$WANG_EXE" test tests/ToolRegistry.test.wang --strict --quiet -j 4          # 8 passed
"$WANG_EXE" test tests/ToolRegistry.test.wang --strict --quiet -j 4 --native # 8 passed, 0 unsupported
"$WANG_EXE" test tests/EditorTools.test.wang --strict --quiet -j 4           # 6 passed
"$WANG_EXE" test tests/EditorTools.test.wang --strict --quiet -j 4 --native  # 6 passed, 0 unsupported
"$WANG_EXE" test tests/ContextPack.test.wang --strict --quiet -j 4           # 4 passed
"$WANG_EXE" test tests/ContextPack.test.wang --strict --quiet -j 4 --native  # 4 passed, 0 unsupported
"$WANG_EXE" test tests/AgentCli.test.wang --strict --quiet -j 4              # 12 passed
"$WANG_EXE" test tests/AgentCli.test.wang --strict --quiet -j 4 --native     # 12 passed, 0 unsupported

"$WANG_EXE" build-bin src/AgentCli.wang -o build/aot-cli --no-plugins        # 36 modules
./build/aot-cli/blackengine tools
./build/aot-cli/blackengine call editor.stats
./build/aot-cli/blackengine batch '[{"tool":"editor.entity.add","args":{}},{"tool":"editor.stats","args":{}}]'

pwsh -NoProfile -File tools/be.ps1 agent tools
pwsh -NoProfile -File scripts/test-agent.ps1                                 # 13 passed, 0 failed
pwsh -NoProfile -File ci/blackengine-ci.ps1 run -Stage agent                 # succeeded 23.01s
pwsh -NoProfile -File ci/test-ci.ps1                                         # 221 passed, 0 failed
```

## 7. 边界与限制

- 每次 CLI 进程启动都是新的 `EditorState`；需要多步状态联动时用 `batch`，或在外部用 `editor.save` / `editor.load` 显式持久化。
- 不提供 daemon、socket、HTTP/SSE 或 stdio 常驻协议；生命周期由调用方进程管理。
- Wang 无 try/catch：CLI 参数中的非法 JSON 会让进程直接退出；工具业务错误以 `{"ok":false,"error":...}` 返回。
- 没有反射：工具表显式注册，执行器显式 if 链；新增工具必须同时加 schema、执行分支和测试。
- 资源/工具名按小写精确字节匹配；路径原样交给文件层。
- 未在 Windows / macOS / ARM 本机复跑；结论仅覆盖 Linux x64。
