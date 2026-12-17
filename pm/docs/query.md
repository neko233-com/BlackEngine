# PM Agent 按需查询

先用 `--agent` 读取项目规模和修订号，再按岗位或负责人查看一页任务。需要判断交付证据、排期或依赖时，单独查询目标 ID。查询直接读取已校验的看板，无需生成完整 JSON 报告、HTML 或启动浏览器。

## 查看一页任务和一项详情

在仓库根目录的 pwsh 7.7+ 会话中运行。示例读取当前目录，查看其他项目时把 `$root` 设为含 `Editor/production.tsv` 的项目根目录。缺少该文件会得到空看板。

```powershell
. ./scripts/guard.ps1
$pm = (Get-Item -LiteralPath ./build/pm/blackengine-PM.exe).FullName
$root = (Get-Location).Path
$base = @('--project', $root, '--agent')
$summary = Invoke-BeProcess $pm $base 20 | ConvertFrom-Json
$summary

$filter = @('--section', 'tasks', '--role', 'code', '--limit', '8')
$page = Invoke-BeProcess $pm ($base + $filter) 20 | ConvertFrom-Json
if ($page.revision -ne $summary.revision) { throw '看板已更新，请重新查询' }
$page.rows
if ($page.rows.Count -gt 0) {
    $one = @('--section', 'tasks', '--id', $page.rows[0].id)
    $detail = Invoke-BeProcess $pm ($base + $one) 20 | ConvertFrom-Json
    if ($detail.revision -ne $page.revision) { throw '任务已更新，请重新查询' }
    $detail.rows[0].details
}
```

若 `offset + rows.Count < total`，可沿用同一组筛选条件，将下一页的 `--offset` 设为当前 `offset + rows.Count`。每次运行读取独立快照。修订号变化后应重新查询，避免翻页时漏项或重复计数。需要保存时，将最近核对过的 `revision` 传入写请求的 `expect`。写入冲突后先复核变更。使用 `--pipe --agent` 写入时只能请求摘要。

## 选择数据

成功时 CLI 返回 `ok=true` 和当前 `revision`。默认 `--section summary`。省略分区并提供任务筛选参数时会自动选择 `tasks`。

| 分区 | 返回内容 |
| --- | --- |
| `summary` | `taskCount`、`assetCount`、`flowCount`、`historyCount`、`backend` |
| `tasks` | 每行有 `id`、`title`、`status`、`owner`、`role`、`blocked`、`progress`。进度为字符串，空字符串表示未填，`"0"` 表示已填零 |
| `tasks --id ID` | 在精简行上增加 `start`、`end`、`depends`、`asset`、`conflict`、`details`。详情只含该任务登记过的键，`depends` 为逗号分隔的直接前置 ID |
| `assets` | 每行有 `path`、`tags`，标签保留逗号分隔格式 |
| `flows` | 每行有 `id`、`from`、`to`、`resource`、`amount`、`task`，数量保留字符串格式 |
| `history` | 每行有 `revisionName`、`decision`、`taskIds`，历史 ID 可以指向已删除任务 |
| `coordination` | 直接返回范围冲突、改版影响和交接诊断。明细受限时检查 `truncated` 以及各项总数 |
| `economy` | 直接返回经济循环诊断。检查 `balanced` 和 `issueCount` 判断问题，`ok` 仅表示查询成功 |
| `acceptance` | [分组验收](acceptance.md)。按 `--group` 筛选，`--results` 提供外测结果，检查 `ready` 与全清单 `allReady`。不接受 `--since`、分页或写事务 |

`tasks`、`assets`、`flows`、`history` 共用 `rows` 数组和 `total`、`offset`、`limit` 三个分页字段。按源表顺序返回，先筛选再分页，`total` 为全部匹配行数。命令行偏移从 0 起，最大 65536，每页 1 到 64 行，默认 16。越过末尾或 ID 无匹配时返回空数组。摘要与诊断不接受命令行分页。

只有任务可使用 `--role`、`--owner`、`--id`。条件同时生效。岗位使用看板定义的小写代码，负责人按完整名称忽略大小写匹配，ID 区分大小写。关闭后端不会删除已有后端任务，列表和摘要仍包含它们。

## 只取任务需要的列

在上面的 pwsh 会话中，先读取状态列，再单独取一项的交接资料。

```powershell
$status = Invoke-BeProcess $pm ($base + @('--fields','id,status,blocked','--limit','8')) 20 | ConvertFrom-Json
if ($status.rows.Count) {
    $handoff = Invoke-BeProcess $pm ($base + @('--id',$status.rows[0].id,'--fields','id,details')) 20 | ConvertFrom-Json
    if ($handoff.revision -ne $status.revision) { throw '看板已变化，请重新查询' }
    $handoff.rows
}
```

`--fields` 仅用于只读 `--agent` 任务查询，可省略 `--section tasks`。可选列为 `id,title,status,owner,role,blocked,progress,start,end,depends,asset,conflict,details`，名称区分大小写。逗号两边不加空格。未知、重复或空列会报错。显式选择时允许多行详情，也可以省略 ID。需要合并多次结果时建议保留 ID。分页、修订号和总数仍然返回。缓存键需包含字段选择，修改字段时去掉 `--since`。

## Wang 接口

`query.project_tasks(b,role,owner,id,offset,limit,fields)` 直接从看板生成指定列，使用 `query.field_error(fields)` 可在读取缓存前校验列名，空字符串返回值表示通过。

在 PM 源码中导入 [query.wang](../src/query.wang) 并调用 `query.select(b, section, role, owner, id, offset, limit)`。前三个筛选字符串 `role`、`owner`、`id` 传空串表示不筛选，`offset` 和 `limit` 为 `int64`。接口接受非负偏移，调用方传入的偏移超过总数时直接返回空页。摘要和诊断也传入默认参数 `0,16`。非法看板、未知分区、无效筛选或越界分页参数返回 `ok=false` 和 `error`。纯查询不添加项目名和修订号，由 CLI 在成功结果上附加修订号。

## 轮询与提交预检

如果已缓存同项目、同查询的结果，在 `--agent` 只读命令后附加 `--since` 和该快照的 64 位小写 SHA-256。账本未变时只收到 `{"ok":true,"unchanged":true}`，此时沿用缓存。更换查询、切换项目或丢失缓存后应去掉该参数。文件发生变化则收到正常数据与新修订号。

网页导出的 JSONL 清单可先用 `--pipe --dry-run` 预检。每一行的 `revision` 表示当前磁盘版本，`nextRevision` 是预计提交版本，`bytes` 为实际编码后的 UTF-8 字节数。预检不会锁住后续修改。提交仍需匹配原修订号，如果其他 Agent 已写入，需重新核对差异。

若输入第 2 行的第 3 个操作失败，返回对象会带有 `request=2`，`error` 以 `Operation 3` 开头。两处编号都从 1 开始。该行整体回滚，后面的行不会执行。排查问题只需查看失败行和涉及的任务。
