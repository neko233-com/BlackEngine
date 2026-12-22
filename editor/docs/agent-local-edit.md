# 让 Agent 在本地预览并修改工程

在 BlackEngine 仓根使用 pwsh 7.7。传入明确的工程目录。`editor inspect`、`editor preview` 和 `editor patch` 都在创建窗口前返回，读取工程时不执行项目脚本。独立的 `be agent` 工具目录有自己的命令协议。

## 先读取能力和版本

```powershell
$be = './tools/be.ps1'
$project = './MyGame'
$api = & $be editor inspect $project agent | ConvertFrom-Json
$api.fields
$state = & $be editor inspect $project scene --node 1 | ConvertFrom-Json
$preview = & $be editor preview $project scene --node 1 --expect $state.revision --name '入口灯' | ConvertFrom-Json
$preview | Select-Object file,revision,nextRevision,changed,changedFields,value
```

`--node` 使用场景中已有的稳定数字 ID。没有 `--node` 和 `--query` 时读取完整场景，修改场景时必须指定 `--node`。`be.agent/1` 列出当前构建的 `inspect`、`preview`、`patch` 目标、`query` 参数和可编辑字段。`player` 与 `library` 只读，既有 `production` 命令仍用自己的 `--op` 参数，不支持预览。

## 分页定位节点

只需要稳定 ID 时，使用 `--query` 在节点名称和网格类型或路径中查找字面子串。英文忽略大小写，可与中文混合，不解析正则表达式。一个节点同时命中名称和网格也只返回一次。下面先查找名称或网格含 `cube` 的节点。

```powershell
$page = & $be editor inspect $project scene --query cube --limit 10 | ConvertFrom-Json
$page.items | Select-Object id,name,mesh,parent
if ($null -ne $page.nextOffset) {
    $next = & $be editor inspect $project scene --query cube --limit 10 --offset $page.nextOffset --expect $page.revision | ConvertFrom-Json
}
```

`total` 是整份场景的匹配数。`offset` 从 0 开始，按源文件顺序跳过匹配项。`nextOffset` 指向下一页，末页和空结果为 `null`。`id` 和 `parent` 使用整数，根节点的 `parent` 为 `null`。消费端应保留 64 位整数精度。选择目标后，把它的 `id` 传给 `--node`，把该页的 `revision` 传给预览和提交的 `--expect`。若翻页时版本冲突，从第一页重新读取。

查询只用于 `inspect scene`，不能和 `--node` 共用。关键字不能全为空白。`--limit` 默认 25，范围 1–100。`--offset` 范围 0–16384。两者只接受无前导零的十进制非负整数。分页限制返回的记录数，打开工程仍会按原流程检查场景和关联模型。

## 可编辑字段

| 目标 | 字段与约束 |
|---|---|
| `scene` | `name`、`rgb`、`position`、`scale`、`yaw`、`actor`。位置和缩放是三个逗号分隔的数，颜色是六位十六进制。空节点或已移除材质的节点不能修改颜色。 |
| `game` | `title`、`speed`（1–4）、`palette`（0 或 1）、`width`、`height`（240–8192）、`device` 和 `orientation`（`portrait` 或 `landscape`）。设备来自工程内 `assets/devices.json`。显式尺寸先应用，再解析设备和方向。 |

预览不会保存文件或写入撤销历史。`value` 只含所选节点或游戏设置。`changedFields` 列出最终变化的字段，设备和方向的效果体现为 `width`、`height`。`changed` 按完整文档文本比较。`revision` 和 `nextRevision` 分别对当前和预期的**整份文档**计算 SHA-256。输出为单行 JSON，响应中的排版不能用来重算文件摘要。

## 确认后提交

沿用原来的 `revision` 和完全相同的字段。预览不锁住工程，依赖文件也可能在两次调用之间改变。`patch` 会再次验证并按现有文档锁、磁盘基线检查、原子写入及回读流程保存。

```powershell
if ($preview.changed) {
    $saved = & $be editor patch $project scene --node 1 --expect $state.revision --name '入口灯' | ConvertFrom-Json
    if ($saved.revision -cne $preview.nextRevision) { throw '保存结果与预览不同，请重新读取场景' }
}
```

预览游戏设置时也使用同一流程。

```powershell
$settings = & $be editor inspect $project game | ConvertFrom-Json
& $be editor preview $project game --expect $settings.revision --speed 4 --device iphone-17 --orientation portrait
```

也可直接调用预编译的 `Editor`，将 `editor preview PROJECT scene` 改写成 `--engine ENGINE_ABSOLUTE --project PROJECT_ABSOLUTE --preview scene`，其他字段不变。原生程序对选项或内容错误返回退出码 2，版本冲突返回 3 和 `Revision conflict`。保存冲突或写入失败也返回 3，须重新读取磁盘。pwsh 包装器在子进程失败时抛出异常。发生冲突先重新读取、合并并预览，不要盲目覆盖。

## 本机证据

macOS M4，Wang Release `34E528581AFFD17634AEDD852C0F0611464FC35A9F129D60D2B53010D896DF4C`。在仓根使用以下命令只复测[本模块](../tests/AgentEdit.test.wang)。

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
Push-Location ./editor
try {
    $file = 'tests/AgentEdit.test.wang'
    Invoke-BeProcess $w @('check',$file,'--ownership') 60 -SlotWaitSeconds 30
    $case = @('test',$file,'--strict','-j','1')
    Invoke-BeProcess $w $case 60 -SlotWaitSeconds 30
    Invoke-BeProcess $w ($case+'--native') 60 -SlotWaitSeconds 30
} finally { Pop-Location }
```

严格所有权检查通过。首次预览验证中 VM 与 native 各通过 5 项。另在带中文和空格的临时 Demo3D 工程使用 [CLI](../../scripts/editor.ps1) 发现命令和预览节点，再用同一 [Editor 入口](../src/Project.wang) 无窗提交。修改名称后还原该名称即可逐字节恢复原场景。游戏设置预览与保存均得到 `speed=4`、1206×2622，提交版本与预测一致。重复同值预览返回 `changed=false`。只读身份仍可读取。

七项拒绝检查包括预览版本过期、混用动作、重复参数、预览只读身份、有效名称后跟非法坐标、未知节点、提交后用旧版本再次修改。通过比较临时工程的文件摘要验证均未改动。没有修改用户工程、启动窗口或验证 Windows、Linux 和已安装发行版。

检索增量测试使用 `Query` 过滤器，VM 与 native 各通过 2 项，覆盖最大 64 位有符号 ID、父节点、中文与英文混合检索和分页边界。另在受管 Demo3D 副本的 47 个原节点后追加 512 个名为“花园A”或“花园a”加序号的空节点。`--query 花园a --limit 2` 返回 512 个匹配，第一页 ID 依次为 19999、19998，`nextOffset=2`。文件长 49,410 字节，单页 JSON 为 306 字节。按该版本从偏移 510 读取到最后两项，末项 ID 为 19488。按检索得到的 ID 读取、预览和提交，保存版本与预测一致。另有六项非法参数返回 2，保存后按旧版本请求下一页返回 3，均未改变工程文件。
