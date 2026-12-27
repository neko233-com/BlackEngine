# 制作排期与资产标签

独立的 Wang 模型 `ProjectBoard.wang` 通过 `ProductionBoard` 管理任务和资产标签。编辑器将它们保存在项目的 `PM/production.tsv`。模型不读写文件，不解析真实文件位置，也不运行项目脚本。其他宿主可直接使用 TSV 字符串和 JSON 操作对象。

## 文件格式

空字符串表示没有任务和标签。非空文件使用无 BOM 的 UTF-8，第一行必须是 `BEPROD1`。每行用实际的 Tab 分列，不支持注释、空行或多行字段。支持 LF、CRLF 和可选的末行换行。总量不得超过 65536 个 UTF-8 字节，最多 512 个任务。

示例中的 `t2` 依赖 `t1`。即使前置任务写在后面，也能正确解析。`t1` 的状态为 `done`，所以 `t2` 未被阻塞。

```text
BEPROD1
task	t2	pv	林宇	制作先导片	2026-12-21	2026-12-23	doing	t1	assets/视频/先导片.mp4
task	t1	animation	陈霖	完成角色动作	2026-12-18	2026-12-20	done		assets/角色/挥手.clip
asset	assets/视频/先导片.mp4	宣传,首发
asset	assets/角色/挥手.clip	角色,动作
```

任务行固定为十列，第一列是 `task`，后续九列对应 `WorkItem` 字段。可空字段也必须保留分隔符。

| 字段 | 规则 |
| --- | --- |
| `id` | 全表唯一，区分大小写。首字符为英文字母或数字，后续还可以使用下划线和短横线，长度 1 至 64 |
| `role` | 岗位标识，见下表 |
| `owner` | 负责人，最长 64 个字符。空串表示待分配 |
| `title` | 任务名称，长度 1 至 256 个字符 |
| `start`、`end` | 公历 `YYYY-MM-DD`，年份 0001 至 9999，结束日期不能早于开始日期 |
| `status` | `todo`、`doing`、`review` 或 `done` |
| `depends` | 可空。用英文逗号连接前置任务 ID，禁止缺失目标、重复目标、自引用和循环依赖 |
| `asset` | 可空。项目相对路径，允许尚未制作完成、尚未加入标签表的文件 |

`roles()` 按以下顺序返回十二个岗位标识。

| 标识 | 岗位 | 标识 | 岗位 |
| --- | --- | --- | --- |
| `design` | 策划 | `code` | 程序 |
| `art` | 美术 | `qa` | 测试 |
| `release` | 版本发布 | `frontend` | 前端 |
| `backend` | 后端 | `animation` | 动画 |
| `cinematic` | 过场演出 | `pv` | 宣传片 |
| `publishing` | 发行 | `audio` | 音频 |

标签行固定为三列，即 `asset`、`path`、`tags`。后两列对应 `TaggedFile`。标签用英文逗号分隔，每个标签允许 1 至 64 个字符，可使用中文。忽略大小写后，同一路径只能出现一次，同一条记录不能包含重复标签。删除标签时通过接口传空串，文件中移除整条记录。

相对路径最多 240 个字符，使用正斜杠。允许 `PM/`、`assets/`、`src/`、`Editor/` 下的多级文件，以及根目录的 `blackengine.project.json`、`game.settings.json`、`gamepad.settings.json`、`keyboard.settings.json`、`player.settings.json` 和 `wang.toml`。禁止绝对路径、连续斜杠、反斜杠、`..`、隐藏路径段、设备名、尾部句点、冒号及 Windows 文件名非法字符。这里只检查路径文本，宿主访问磁盘前仍需验证目录和文件。

字段内禁止 Tab、回车、换行、控制字符、BOM、双向控制符和 Unicode 行分隔符。标题、负责人、单个标签、详情值、资源名、普通环节名、改版名和改向依据禁止首尾空白，也不能以 `=`、`+`、`-`、`@` 开头。

## 任务详情、后端设置、资源流与改版历史

这些记录和任务、资产使用同一份文件、同一修订号和同一个总字节上限。旧表无需转换。可将下列示例行追加到上面的示例文件。

```text
setting	backend	off
detail	t1	sketch	assets/角色/挥手草稿.png
detail	t1	deliverable	循环动作片段和触点清单
detail	t2	notes	保留字幕安全区
detail	t2	progress	60
detail	t2	revisionName	第二版
detail	t2	disposition	rework
flow	reward	@source	背包	金币	100	t1
flow	payment	背包	商店	金币	60	t2
flow	spend	商店	@sink	金币	60	t2
history	第二版	保留角色挥手，重新剪辑开场	t1,t2
```

- `setting` 固定三列，后两列为 `backend` 和 `on` 或 `off`。全表最多一行。省略时默认开启，重新编码旧表不会自动补行。关闭后保留后端任务、详情、关联和岗位计数。
- `detail` 固定四列，后面依次为 `taskId`、`key`、`value`。任务必须存在，同一任务的同一字段只能出现一次。值为非空单行文本。路径形式的详情也按文本保存，模型不会访问这些文件。
- `flow` 固定七列，后面依次为 `id`、`from`、`to`、`resource`、`amount`、`task`。流 ID 与任务 ID 格式相同，分别检查唯一性。首尾环节可使用中文名称。外部来源 `@source` 只能用于 `from`，外部消耗 `@sink` 只能用于 `to`。数量为 1 至 1000000000 的十进制整数字符串，不含符号、小数点、前导零或指数。关联任务可留空，须保留最后一个 Tab。
- `history` 固定四列，后面依次为 `revisionName`、`decision`、`taskIds`。改版名区分大小写且全表唯一，改向依据必须非空。旧任务 ID 用英文逗号分隔，至少一项，单条历史内不允许重复。历史只记录当时的 ID，允许已删除的任务。不同改版可以提及同一任务。

| 详情键 | 内容 |
| --- | --- |
| `sketch`、`final`、`effect` | 草稿、终稿、效果说明或引用 |
| `scene`、`prefab`、`filename` | 场景、预制体和交付文件名 |
| `module`、`doc` | 模块与文档 |
| `notes`、`deliverable` | 补充说明和交付标准 |
| `model`、`evidence` | 模型和验收证据 |
| `progress` | 进度，字符串 `0` 至 `100`，不带百分号和前导零。未填与零进度不同 |
| `scope` | 互斥范围标识，供宿主核对同一范围内的并行方案 |
| `revisionName`、`decision` | 当前任务所属改版与改向依据 |
| `disposition` | `keep` 保留、`rework` 返工、`cut` 取消、`review` 待评审 |

解析器支持先写详情或流向，再声明关联任务。普通任务编辑保留详情。删除任务时同步删除其详情。若其他任务依赖它，或仍有资源流关联它，则整次删除失败。需要先解除关联或删除相应流向。资源可以循环流转，任务依赖不能循环。流向连通性及收支由报表层核算。

修改任务的改版字段只影响当前任务。要记录不可覆盖的改版决定，另用 `history` 操作追加一条历史。删除旧任务时历史仍保留，自动生成的任务 ID 也会避开已存入历史的编号。历史记录不包含任务全文，需要完整旧版本时应另外保留文件版本。

## 编辑与排期

- `parse(text)` 返回 `ProductionBoard`。无效文档的 `ok` 为假，`error` 给出原因，所有记录列表为空。`encode(b)` 统一输出 LF，依次写任务、资产、显式设置、详情、资源流和改版历史，保留各类记录的原有顺序，不附加末行换行。空表编码为 `BEPROD1`。
- 新增任务先用 `blank()` 创建工作副本，`next_id(b)` 返回最小可用的 `t1`、`t2` 等编号，满额时为空串。默认岗位为 `design`，状态为 `todo`。用 `index(b,id)` 查询从零开始的下标，找不到时返回 -1。
- 修改已有任务先调用 `copy_task(b.tasks.Get(i))`，编辑副本后用 `put(b,t)` 提交。替换任务保留原位置，新增任务排在末尾。`remove(b,id)` 拒绝删除仍被引用的任务。请将已发布的列表视为只读，成功提交后重新读取当前列表。
- `tag(b,path,tags)` 写入或替换标签，`tags(b,path)` 返回以逗号连接的原文，未标记时返回空串。修改标签不改变任务中的文件关联。
- `blocked(b,t)` 在任意直接前置任务未完成时为真。`conflict(b,t)` 在同一负责人有另一条首尾日期相交的任务时为真。负责人比较忽略大小写，未分配的任务不互相冲突。状态不影响排期重叠判断。阻塞与冲突只作提示，不阻止保存有效任务。
- 每次提交先验证整份候选数据。失败时函数返回 `false`，保留原任务、标签和检查结果，`error` 给出原因。原表仍有效时 `ok` 保持为真，可直接更正并重试。成功后清除错误。

## JSON 接入

`apply_json(b,op)` 每次处理一个 JSON 对象。所有字段必须是字符串，未知操作、未知字段和类型不符均拒绝。`put` 按 ID 局部更新，省略字段保留旧值。新增时必须提供 `id`、`title`、`start`、`end`，其余字段使用 `blank()` 默认值。清空负责人、前置任务或文件关联时显式传空串。

以下每行是一次独立调用的参数。

```jsonl
{"op":"put","id":"t3","role":"audio","owner":"陈霖","title":"配音复核","start":"2026-12-24","end":"2026-12-24","depends":"t2"}
{"op":"put","id":"t3","status":"review","depends":""}
{"op":"tag","path":"assets/音频/对白.wav","tags":"配音,复核"}
{"op":"tag","path":"assets/音频/对白.wav","tags":""}
{"op":"detail","id":"t3","key":"module","value":"对白混音"}
{"op":"detail","id":"t3","key":"module","value":""}
{"op":"detail","id":"t3","key":"progress","value":"100"}
{"op":"detail","id":"t3","key":"disposition","value":"keep"}
{"op":"history","revisionName":"第三版","decision":"保留已核验配音","taskIds":"t2,t3"}
{"op":"backend","value":"off"}
{"op":"flow","id":"budget","from":"@source","to":"制作","resource":"工时","amount":"8","task":"t3"}
{"op":"unflow","id":"budget"}
{"op":"remove","id":"t3"}
```

`detail` 用 `id` 指定任务，`key` 指定字段，`value` 为空串时删除该字段。省略 `value` 会报错。`backend` 接受字符串 `on` 或 `off`。`flow` 按流 ID 新增或替换，必须提供 `from`、`to`、`resource`、`amount`。省略 `task` 时，新流默认为空，既有流保留原关联。显式传空串清除关联。`unflow` 按流 ID 删除。

`history` 仅允许追加，必须同时提供 `revisionName`、`decision`、`taskIds` 三个字符串。重复提交同名改版会失败，不会替换原记录。模型没有编辑或删除历史的管道操作。

`report(b)` 返回 JSON 对象。`ok` 与 `error` 分别表示当前表是否可用和最近的错误。`taskCount`、`assetCount`、`blockedCount`、`conflictCount` 分别统计任务数、标记文件数、被阻塞任务数和发生冲突的任务数。两条任务互相冲突时计两项。`roles` 包含全部十二个岗位的任务数，含零值。

- `backend` 是布尔值。`tasks` 逐项保留九个原始字段并添加布尔字段 `blocked`、`conflict` 及对象 `details`。没有详情时对象为空。
- `assets` 逐项包含 `path` 和 `tags`。依赖和标签均保留逗号分隔字符串。
- `flows` 按录入顺序返回 `id`、`from`、`to`、`resource`、`amount`、`task` 六个字符串字段，包括数量和空的任务关联。
- `history` 按追加顺序返回 `revisionName`、`decision` 和 `taskIds` 三个字符串字段。未记录改版时返回空数组。
