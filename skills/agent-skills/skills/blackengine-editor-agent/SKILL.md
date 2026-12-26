---
name: blackengine-editor-agent
description: 通过 BlackEngine Editor CLI 的 inspect / preview / patch 安全修改场景、游戏设置与 Prefab，理解 revision / --expect / --expect-next 冲突协议、批量 --edits、agent 工具面（be agent tools|resources|call|batch|pack）与查询脚本 read-scene/read-graph。用于 Agent 编辑工程、定位节点、批量改场景或处理 Preview conflict。
license: MIT
metadata:
  author: neko233-com
  version: "0.1.0"
---

# BlackEngine Editor Agent 编辑协议

**Related skills:** `blackengine-project-setup`、`blackengine-gameplay-frame`、`blackengine-debugging`。

修改已有工程优先走 Editor CLI，而不是手改场景 JSON / BE2 二进制或凭标题猜节点。流程固定为：**定位 → 读取 revision → preview → 核对 → patch（带 `--expect-next`）→ 回读**。

## 1. 能力表与只读检查

```powershell
$be = './tools/be.ps1'
$project = './MyGame'
$api = & $be editor inspect $project agent | ConvertFrom-Json
$api.fields
$api.query
$api.batch
```

| 入口 | 读取 |
| --- | --- |
| `editor inspect PROJECT agent` | 当前版本可用命令、可改字段、批量限制 |
| `editor inspect PROJECT scene [--node ID | --query TEXT]` | 场景节点、`revision`、`nextOffset` |
| `editor inspect PROJECT game` | `game.settings.json` 当前字段与 `revision` |
| `editor inspect PROJECT player` | 只读应用身份（`player.settings.json`） |
| `editor inspect PROJECT library` | 只读资源库信息 |
| `editor inspect PROJECT production` | 只读制作元数据（`--op` 操作） |
| `editor inspect PROJECT scene --node ID --expect REV` | 指定版本读取单节点 |

- 分页：`--query` 在名称与网格字段做字面子串查找（英文忽略大小写）；`--limit` 默认 25、范围 1–100；`--offset` 默认 0、范围 0–16384。`nextOffset` 为 `null` 表示末页。翻页时带上第一页的 `revision`。
- `--node` 与 `--query` 互斥；同时省略返回完整场景。
- 旧工程主场景可能是 `game.scene.json`；以返回的 `file` 为准。
- 查资源/场景完整信息用只读脚本：`tools/read-scene.ps1 <scene> -Inspect` / `-InspectActors` / `-InspectModels`，`tools/read-graph.ps1 <graph> -Inspect [-AssetGroup NAME]` / `-Impact ID`。

## 2. 单节点修改

```powershell
$page = & $be editor inspect $project scene --query cube --limit 10 --offset 0 | ConvertFrom-Json -DateKind String
$id = [string]$page.items[0].id
$node = & $be editor inspect $project scene --node $id --expect $page.revision | ConvertFrom-Json -DateKind String
$edit = @('--node', $id, '--expect', $node.revision, '--name', '入口灯')
$trial = & $be editor preview $project scene @edit | ConvertFrom-Json -DateKind String
$trial | Select-Object file,revision,nextRevision,changed,changedFields,value
if ($trial.changed) {
    $saved = & $be editor patch $project scene @edit --expect-next $trial.nextRevision | ConvertFrom-Json -DateKind String
    if ($saved.revision -cne $trial.nextRevision) { throw '回读场景核对保存结果' }
}
```

- 节点 ID 是场景内稳定整数；跨文件引用用资源 GUID（`be asset` / `read-graph.ps1`）。
- 节点可改字段（因版本而异，以 `agent` 能力表为准）：`name`、`rgb`、`position`（3 元数组）、`scale`（3 元数组）、`yaw`（数值）、`actor`（0=静态，1–16 角色槽）。
- `preview` 不写盘、不改撤销历史；`changed=false` 且内容相同时不重写文件。

## 3. 一次修改多个节点（--edits）

```powershell
$edits = ConvertTo-Json -Compress -InputObject @(
    @{ id = $page.items[1].id; name = '右侧 灯'; yaw = 12 }
    @{ id = $page.items[0].id; name = '左侧 灯' }
)
$fields = @('scene', '--expect', $page.revision, '--edits', $edits)
$trial = & $be editor preview $project @fields | ConvertFrom-Json -DateKind String
$saved = & $be editor patch $project @fields --expect-next $trial.nextRevision | ConvertFrom-Json -DateKind String
```

- `--edits` 仅用于同一场景：1–64 个对象、总长 ≤ 16,384 字符；每项 `id` 为未加引号的非负 64 位整数且至少一个字段；同一节点只出现一次；不能与 `--node` 或其他编辑字段同用。
- 任一项错误则整批不保存；`items` 只列变动字段；预览和提交返回的 `revision` 是原版本，`nextRevision` 是预计/实际保存后的整份文档版本。
- 改 `game.settings.json` 同样走 `preview ... game --expect REV --speed 4` 再 `patch`；改 `player.settings.json` 走只读 `player` 检查，不自动改应用 ID。
- 单节点提交返回 `revision`（保存后的版本）；批量提交用 `nextRevision` 继续。

## 4. Agent 内置工具面

```powershell
& $be agent tools | ConvertFrom-Json
& $be agent resources | ConvertFrom-Json
& $be agent stats  | ConvertFrom-Json
& $be agent call TOOL '<json-args>' | ConvertFrom-Json
& $be agent batch '<json-array>' | ConvertFrom-Json
& $be agent pack --text '<question>' | ConvertFrom-Json
```

- 引擎内置 `ToolRegistry`/`ToolExecutor` 与编辑器工具（含可整组撤销的 `editor.prefab.compose`）走同一套 CLI；`batch` 在进程内连续执行。
- `pack` 生成确定性上下文包；不要把整仓库贴进上下文。
- 可修改任意受信任工程前，先看 `editor inspect PROJECT agent` 的 `fields` 与退出码约定。

## 5. 退出码与冲突处理

- 成功退出码 0，stdout 单行 JSON。
- 参数/字段非法返回 2。
- 版本冲突返回 3（`{"error":"Revision conflict"}` / `Preview conflict`）：**回读磁盘 → 重新查询 → 重新 preview → 用新的 `nextRevision` 再 patch**。不要重复提交旧参数。
- `Invoke-BeProcess` 调用时从 `$_.Exception.Data['BlackEngine.EditorExit']` 取原生退出码。
- 不要手改 `assets/**/*.meta` GUID；重命名/移动资源用 `be asset rename|move|ensure|verify`。

## 6. 红线

- 不直接写 `assets/*.scene` 的二进制 BE2 或绕过 Editor 修改生成物。
- 不根据相邻节点或旧缓存猜测节点 ID；每次都从当前 `revision` 的查询结果取。
- 不用 `osascript`、模拟点击等方式替代本 CLI；桌面端统一走受信 `deskdive` 或本流程。
- 编辑器不会执行工程脚本；不要以为改完设置就已完成运行验证。

## 引擎文档

`docs/agent-cli.md`、`docs/editor-production.md`、`docs/interface-lock.md`、`docs/asset-guid.md`、`docs/prefab.md`、`docs/scene-format.md`、`docs/ui-validation.md`。
