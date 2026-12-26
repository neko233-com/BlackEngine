# Agent 的工程编辑与引擎命令

要修改已有工程，使用 `be editor inspect`、`preview` 和 `patch`。它们在创建原生窗口前返回。要在同一个进程里拼装 Prefab、撤销和重做，使用 [`be agent batch`](#拼装-prefab)。两条路径都从 [tools/be.ps1](../tools/be.ps1) 进入。

## 在工程里定位节点并试改

在 Full 压缩包的解压目录或源码仓库根目录用 pwsh 7.7+ 运行。将 `./MyGame` 换成 Demo2D 或 Demo3D 工程目录。先读取当前 Editor 的 `be.agent/1` 能力表，再查询场景。`fields` 列出允许修改的字段，`query` 描述支持的查询选项。

```powershell
$be = './tools/be.ps1'
$project = './MyGame'
$api = & $be editor inspect $project agent | ConvertFrom-Json
$api.fields
$api.query
$page = & $be editor inspect $project scene --query cube --limit 10 --offset 0 | ConvertFrom-Json -DateKind String
$page.items | Select-Object id,name,mesh,parent
if ($null -ne $page.nextOffset) {
    $next = & $be editor inspect $project scene --query cube --limit 10 --offset $page.nextOffset --expect $page.revision | ConvertFrom-Json -DateKind String
}
```

`--query` 在名称和网格字段中查找字面子串，支持中文，英文忽略大小写。按源文件顺序返回匹配项，`total` 是匹配总数。`--limit` 默认 25，范围 1–100。`--offset` 默认 0，范围 0–16384。末页的 `nextOffset` 为 `null`。翻页时传入第一页的 `revision`，发生冲突就重新查询。节点 `id` 与父节点 `parent` 保留整数精度，根节点的 `parent` 为 `null`。`--node` 与 `--query` 互斥，同时省略时返回完整场景。

### 先预览一个节点

从结果中确认目标，用稳定的 `id` 读取节点详情。下面以第一页首项为例，只试改名称。场景数字 ID 作用于当前场景，跨文件引用使用[资产 GUID](asset-guid.md)。

```powershell
if (!$page.items.Count) { throw '请更换关键词' }
$id = [string]$page.items[0].id
$node = & $be editor inspect $project scene --node $id --expect $page.revision | ConvertFrom-Json -DateKind String
if ($node.revision -cne $page.revision) { throw '场景已改变，请重新定位节点' }
$edit = @('--node', $id, '--expect', $node.revision, '--name', '入口灯')
$trial = & $be editor preview $project scene @edit | ConvertFrom-Json -DateKind String
$trial | Select-Object file,revision,nextRevision,changed,changedFields,value
```

`preview` 检查候选内容，保留工程文件和撤销历史。`value` 只返回选中节点或游戏设置，`revision` 与 `nextRevision` 分别是当前和预计保存后的**完整文档** SHA-256。`changedFields` 显示实际变化的字段。不要从响应中的局部 JSON 重算文档版本。

### 确认后保存

每次提交只写一份文档。从 0.4.2 起，发现接口中的 `expectNext` 给出 `--expect-next`。请同时传入原始版本和预览给出的完整候选版本。即使原始文档未改变，设备清单等依赖也可能让同一条命令产生不同的设置。候选不一致时，编辑器在写入前返回 `Preview conflict` 和退出码 3。收到冲突后重新读取、预览和核对。旧脚本仅传 `--expect` 时仍检查原始版本。

```powershell
if ($trial.changed) {
    $saved = & $be editor patch $project scene @edit --expect-next $trial.nextRevision | ConvertFrom-Json -DateKind String
    if ($saved.revision -cne $trial.nextRevision) { throw '请回读场景核对保存结果' }
}
```

### 一次修改多个场景节点

自 0.4.1 起，`editor inspect PROJECT agent` 会返回 `batch`。以下命令只查找和预览。示例使用随包 Demo3D，`$project` 是 `editor startup-check` 返回的工程路径。换工程时请先确认节点名称和 ID。

```powershell
$be = './tools/be.ps1'
$project = (& $be editor startup-check | ConvertFrom-Json).project
$page = & $be editor inspect $project scene --query cube --limit 2 | ConvertFrom-Json -DateKind String
if ($page.items.Count -ne 2) { throw '当前工程需要两个匹配的节点' }
$page.items | Select-Object id,name
$edits = ConvertTo-Json -Compress -InputObject @(
    @{id=$page.items[1].id; name='右侧 灯'; yaw=12}
    @{id=$page.items[0].id; name='左侧 灯'}
)
$fields = @('scene','--expect',$page.revision,'--edits',$edits)
$trial = & $be editor preview $project @fields | ConvertFrom-Json -DateKind String
$trial.items | ConvertTo-Json -Depth 6
```

确认后使用同一组参数提交。以下命令会修改该场景。

```powershell
if ($trial.changed) {
    $saved = & $be editor patch $project @fields --expect-next $trial.nextRevision | ConvertFrom-Json -DateKind String
    if ($saved.nextRevision -cne $trial.nextRevision) { throw '重新检查磁盘版本' }
    & $be editor inspect $project scene --node $page.items[0].id --expect $saved.nextRevision
}
```

- `--edits` 仅用于同一场景，接受 1–64 个对象，共计不超过 16,384 个字符。每个对象使用一个未加引号的 64 位非负整数 `id`，以及至少一个字段。一个节点只出现一次。不能同时传 `--node` 或其他编辑字段。
- `name`、`rgb` 传字符串，`position`、`scale` 传三个数的数组，`yaw`、`actor`、`meshIndex` 传数值，`active` 传布尔值。`meshIndex` 仅用于 GLB 节点，范围为 0–4095；其他字段沿用单节点限制。父节点与子节点的 `actor` 可以在同一批里一起修改。最终层级须合法。
- `items` 按请求顺序列出 `id`、`changedFields`、`before` 和 `after`。明细只含变动字段。没有变化的项仍保留 ID。预览和批量提交的 `revision` 都是原版本，`nextRevision` 是预计或实际保存的整份场景版本。再次操作用 `nextRevision`。单节点提交仍用 `revision` 返回保存后的版本。
- 任一项错误时不保存。重复应用相同内容不改写文件。版本不符返回退出码 3，重新查询后再决定怎样合并。场景、单节点及游戏设置检查均可带 `--expect`。该命令不跨文件，也不执行工程脚本。

### 修改场景摄像机

`scene` 的 `--camera` 字段替换根级摄像机对象，支持一次预览后按版本写回。`eye` 和 `target` 需要三个坐标，`fov` 范围为 10–120 度。该编辑不需要 `--node`，也不能和节点字段混用。

```powershell
$camera = '{"eye":[0,2.5,5.5],"target":[0,1,0],"fov":75}'
$edit = @('--expect',$page.revision,'--camera',$camera)
$trial = & $be editor preview $project scene @edit | ConvertFrom-Json -DateKind String
if ($trial.changed) {
    $saved = & $be editor patch $project scene @edit --expect-next $trial.nextRevision | ConvertFrom-Json -DateKind String
    if ($saved.revision -cne $trial.nextRevision) { throw '重新读取场景摄像机' }
}
```

### 工程源文件与构建产物

| 入口 | 对应文件与操作 |
|---|---|
| `editor inspect PROJECT agent` | 读取当前版本的命令和字段。工程入口由 `blackengine.project.json` 指定。 |
| `editor inspect PROJECT scene` | 新工程主场景为 `assets/main.scene`。用响应的 `file` 确认实际路径。节点编辑使用 `--node ID`，可修改 `name`、`rgb`、`position`、`scale`、`yaw`、`actor`、`active`、`meshIndex`；场景摄像机通过 `--camera JSON` 编辑。 |
| `editor inspect PROJECT game` | `game.settings.json` 使用独立版本。用该版本执行 `editor preview PROJECT game --expect REV --speed 4`，确认后把 `preview` 换成 `patch`。 |
| `editor inspect PROJECT player` | 只读 `player.settings.json` 中的应用身份。`library` 也只读。`production` 有单独的 `--op` 操作。 |
| `modules build PROJECT NEW_DIRECTORY high web` | 在新目录生成 `modules.json`、`gameplay.pack.json` 和 `gameplay.wanglib`。工程预览和保存不会重建这些文件，也不会更新已发布的 Player。 |

### 处理命令失败

外部进程可以直接调用 `pwsh -NoProfile -File ./tools/be.ps1 editor inspect ./MyGame scene --query cube --limit 10 --offset 0`。当原生 Editor 已返回结果时，标准输出为一行 JSON。成功退出码为 0。参数或字段非法返回 2。版本冲突返回 3 和 `{"error":"Revision conflict"}`，保存冲突或写入失败也可能返回 3。先回读磁盘状态，再合并改动并重新预览。启动前的路径校验或构建错误可能没有 Editor JSON。

在另一份 PowerShell 脚本里通过 `& $be editor …` 调用时，失败抛出异常，用 `try/catch` 处理。原生返回码可从 `$_.Exception.Data['BlackEngine.EditorExit']` 读取。macOS 本机已通过 [source_project.ps1](../editor/tests/source_project.ps1) 验证旧版本和非法字段各只返回一行 JSON、退出码分别为 3 和 2，工程设置摘要保持不变。更多字段约束和检索实测见[编辑器局部修改](../editor/docs/agent-local-edit.md)。

## 项目文件与构建命令

以下命令通过 `tools/be.ps1` 调用本机 Wang 工具。项目路径相对于当前目录。它们独立于进程中的 `agent batch` 注册表。0.4.2 桌面 Full 包内置 GLB、MMD、Git 依赖计划和玩法模块工具。以下命令按需要分别运行。MMD 示例要求对应的模型、动作和贴图已在工程中，未初始化的 gameplay 工程才能使用 `modules init`。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 asset mmd ./MyGame assets/Sail.pmx --motion assets/Sail.vmd --textures
pwsh -NoProfile -File ./tools/be.ps1 package list
pwsh -NoProfile -File ./tools/be.ps1 package plan ./MyGame tween
pwsh -NoProfile -File ./tools/be.ps1 package verify ./MyGame
pwsh -NoProfile -File ./tools/be.ps1 modules init ./MyGame
pwsh -NoProfile -File ./tools/be.ps1 modules plan ./MyGame high web
pwsh -NoProfile -File ./tools/be.ps1 modules build ./MyGame ./Candidate high web
pwsh -NoProfile -File ./tools/be.ps1 modules verify ./Candidate
pwsh -NoProfile -File ./tools/be.ps1 modules check-update ./Player ./Candidate
```

[MMD 检查](mmd-models.md) 成功后补齐工程 GUID。[依赖计划](optional-packages.md) 只输出建议，`verify` 检查实际声明及锁。桌面安装版在所选工程内预览 Git 依赖。`mmd`、`tiled`、`ui` 等路径依赖需要同一引擎源码树，不能用工程里碰巧同名的目录代替。[模块配置](player-modules.md) 的 `init` 只允许初次写入，`plan` 只预览，`build` 需要新的模块目录。最后一条检查已知基础包和候选的模块兼容性，不安装更新。

## 1. 架构：引擎内置能力，统一走 CLI

以下命令使用进程内的 `be agent` 注册表。相关实现见 [ToolRegistry](../src/tools/ToolRegistry.wang)、[EditorTools](../src/editor/EditorTools.wang)、[ContextPack](../src/agent/ContextPack.wang) 和 [AgentCli](../src/AgentCli.wang)。[CLI 验收](../scripts/test-agent.ps1) 与[功能状态](unity-parity.md) 分开记录。

- 引擎拥有**注册表 + 执行器**：`ToolRegistry` 声明工具 schema，`ToolExecutor` 动态派发到真实 `EditorState`。
- `src/AgentCli.wang` 通过 `tools/be.ps1 agent ...` 调用。要将改动写入指定工程，请选择上面的 `editor patch`，或使用对应的 DataAsset 文件命令。
- 仓库**不再包含独立 MCP server 进程、NDJSON 传输、JSON-RPC 信封或相关文档/测试**；`batch` 在同一个 `EditorState` 上连续执行多个工具调用，覆盖原来的多请求会话能力。
- Wang 没有函数指针，但有 `interface` 动态派发，工具面是纯数据、无时钟/随机、可确定性测试。

## 2. 引擎 CLI

Full 版的 `be agent` 使用包内的原生程序。执行下列命令无需预先安装 Wang 或 Git。源码开发时同一入口运行 `src/AgentCli.wang`。

```powershell
$be = './tools/be.ps1'
& $be agent tools
& $be agent resources
& $be agent resource blackengine://scene
& $be agent stats
& $be agent call editor.scene.list
& $be agent call editor.select '{"id":1}'
& $be agent pack text
```

行为约定：

- `tools` / `resources` 返回单个 JSON 对象（`{"tools":[...]}` / `{"resources":[...]}`），按注册顺序，无 JSON-RPC 信封。
- `call <tool> [json-args]` 直接返回执行器结果；未知工具或非对象参数返回 `{"ok":false,"error":"..."}`，不进入执行器。
- `batch <json-array>` 接受 `{"tool":"...","args":{...}}` 数组，按输入顺序返回结果。场景批次共享一个 `EditorState`。文件批次只接受下述 data.set-int。
- `resource <uri>` 经 `ResourceReader` 读取实时内容，返回 `{"ok":true,"uri","mimeType","text"}`。
- `stats` 输出 `tools=<n> calls=<n> rejected=<n>`；`pack text` 与 usage 为纯文本。
- 源码开发入口显式执行 `be agent wanglib` 时才读取旧版 `.whm` 与 `.wanglib` 诊断数据。该命令只用于受信任的开发夹具。Full 版的 `be agent` 不提供此子命令。
- 输出为单行 `Json.Stringify`（键排序），可逐字节断言；纯入口 `CliRun(args) -> string` 可被测试直接调用，`main` 只负责打印。

### 修改 DataAsset 整数

在受信的项目目录运行 `be agent data set-int <path.asset> <field> <integer> [assets/<group>.catalog.json]`。示例见 [ChronoArena 的改值与重导入](../examples/ChronoArena/EnemyData.md)。这是文件命令，不创建场景或编辑器撤销记录。

路径从当前项目的 `assets/` 开始。只修改规范 YAML 中已有的 int 字段，要求 id 与 be.asset/1 侧车一致，整数范围为 ±9007199254740991。传入目录时要求每行只有 id、file、sha256 三个无转义字符串，目标 GUID 和原摘要各自唯一。省略目录只改资产，原摘要失效后导入会拒绝。

调用方检查返回 JSON 的 `ok`。成功返回 path、guid、field、value、sha256 和可选 catalog。失败返回 error。文件分别原子替换，目录写入失败时，只有资产和侧车仍与预期一致才尝试回滚。遇到冲突或进程中断时先核对两份文件，再运行 `be library verify`。

### 批量编辑 DataAsset

在受信项目中执行 `pwsh -NoProfile -File ../../tools/be.ps1 agent batch (Get-Content ./tests/CombatBatch.json -Raw)` 可直接改写源文件。这里使用 [ChronoArena 的示例路径](../examples/ChronoArena/tests/CombatBatch.json)。每项 tool 为 `data.set-int`，args 恰好包含 path、field、value、catalog 四个字符串。整数写作 `"37"`。禁止重复指定同一资产的同一字段，或混入场景工具。

CLI 先检查整批参数和源文件。预检失败的元素提供 error，其他元素返回 ok=false 和 skipped=true。写入阶段遇错停止，先前写入的源文件可能保留。调用方须检查每一项的 ok。文件批次不会创建 EditorState 或导入资源。需要检查游戏数值范围和整组发布时，用 [ChronoArena 预览与应用](../examples/ChronoArena/EnemyData.md)。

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
| `editor.save` | `path:string` | 原子保存当前场景文档。写入失败或实体 ID 为负数、重复时，返回 `scene save failed` 并保留现场和原文件 |
| `editor.undo` | — | 撤销最近一条记录的编辑器动作（返回 `undone`） |
| `editor.redo` | — | 重做最近被撤销的动作（返回 `redone`） |
| `editor.snap.toggle` | — | 切换网格吸附；返回新的 `snap` 状态与 `step` |
| `editor.step` | — | 在 Play 模式记录一次步进请求，CLI 不推进游戏模拟时钟 |
| `editor.load` | `path:string` | 按文件扩展名读取场景。读取失败、场景记录无效或实体 ID 为负数、重复时，返回 `scene load failed` 并保留当前场景和历史 |
| `editor.prefab.compose` | `name, gameObjects, offset?, dryRun?, expectFirstId?` | 预检或一次放置多物件 Prefab，返回 `firstId` 和 ID 映射 |

### 拼装 Prefab

在已解压的 Full 版中可以直接拼装一个物体。以下四条命令共用一份内存场景。撤销后有四个物体，重做后有五个，最后选中编号 4。另一次调用会打开新场景。

```powershell
$plan = '[{"tool":"editor.prefab.compose","args":{"name":"Deck","gameObjects":[{"localId":9,"name":"Ace","mesh":"cube"}]}},{"tool":"editor.undo"},{"tool":"editor.redo"},{"tool":"editor.stats"}]'
$result = & ./tools/be.ps1 agent batch $plan | ConvertFrom-Json
$result | Select-Object ok,selected,entities,undone,redone
```

源码仓库另有一个示例。下面的同一个 batch 新建两张牌，撤销后重做，再读回第二张牌。

```powershell
$plan = Get-Content examples/agent/Hand.json -Raw
pwsh -NoProfile -File ./tools/be.ps1 agent batch $plan
```

`gameObjects` 有 1 至 128 项，每项必须有唯一的整数 `localId`（1 至 1000000）、`name` 和 `mesh`（cube、plane、pyramid）。Prefab 和物件名称为 1 至 64 个字符，可使用 ASCII 字母、数字、下划线、连字符及汉字基本区和扩展 A、B 区。名称须为单个词，例如 `庭灯-01`。可选 Transform 字段 `position`、`rotation`（弧度）、`scale` 都是 [x,y,z]，每轴绝对值至多 100000，缩放至少 0.000001。默认原点、无旋转、单位缩放。可设 `visible` 和整数 `albedo`（0 至 16777215 的 RGB）。整体 `offset` 只平移，不旋转或缩放。

在编辑模式用 `dryRun=true` 预览映射。预检不占用 ID。在同一场景会话中，将预览的 `firstId` 作为整数 `expectFirstId` 传入，可要求放置时沿用同一组 ID。若下一可用 ID 已改变，工具返回错误与当前 `firstId`，应重新预览。此参数只检查 ID 分配，完整工程的并发编辑用工程预览与摘要校验。场景 ID 的上限为 `9007199254740991`。整组必须落在范围内。

成功放置时选中首项，整组只需撤销一次。非法输入和 ID 变化均保留场景、选择与历史。每个 batch 调用独立返回成功或失败。场景保存的是展开后的普通物件，后续没有原模板链接。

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
| macOS arm64 | 已抽验 | M4 上用严格原生 AgentCli 验证本文的创建、撤销、重做与状态查询。Windows 同轮未验证。 |

### 6.1 开发时复验

用 `pwsh -NoProfile -File ./tools/be.ps1 test agent_cli:BatchKeeps` 仅复验批次状态。完整桌面包的发布前检查见[桌面分发](desktop-distribution.md)。早期 Linux x64 的测试记录保留在 Git 历史中。

## 7. 边界与限制

- 每次调用场景工具都从新的 `EditorState` 开始。需要多步状态联动时用同一 `batch`，或用 `editor.save` / `editor.load` 显式持久化。
- 不提供 daemon、socket、HTTP/SSE 或 stdio 常驻协议；生命周期由调用方进程管理。
- `agent call` 和 `agent batch` 在分发前检查 JSON，限制 1 MiB UTF-8、64 层、65,536 个词法单元。畸形或不可表示的数字返回一行 `{"ok":false,"error":"..."}`，能定位时包含从 0 开始的 UTF-8 字节位置。检查 `ok`，不要仅根据进程退出码判定业务成功。
- 没有反射：工具表显式注册，执行器显式 if 链；新增工具必须同时加 schema、执行分支和测试。
- 资源/工具名按小写精确字节匹配；路径原样交给文件层。
- 本轮仅验证 macOS arm64。Windows 和 Linux 上的完整分发包仍需分别验收。
