# blackengine-PM

[BE 内置 PM 工作台](../editor/README.md#pm-工作台与设计参考图)和独立制作排期工具共用项目数据。日常排期读取 `PM/production.tsv`。只有显式查询分组验收时才读取验收清单和指定的外测结果。新目录也能用，不需要游戏入口、场景、运行时或 Wang GUI。当前原生宿主支持 Windows x64。

## 开始工作

从仓库根目录的 pwsh 7.7+ 会话运行。最后一条打开交互窗口，窗口由系统 Edge 承载。启动器等待窗口关闭，最长八小时。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 pm build
pwsh -NoProfile -File ./tools/be.ps1 pm open .
```

构建结果在 `build/pm/`。窗口需要同目录下的 `pm.html`，可选的 13 个工作流技能放在 `skills/`。仅运行数据管道时，可以单独使用 `blackengine-PM.exe`。双击可执行文件时默认以工作目录为项目，推荐指定项目路径。

1. 打开时间线查看前置关系，拖动色条调整日期，拖动右端修改工期。按 Esc 取消当前拖动。双击不是必需操作，点击任务即可编辑。
2. 在「岗位交付」切换岗位，记录[草图、成图、音频说明、文档与模块](docs/deliverables.md)。后端开关位于岗位表上方。关闭后端保留资料并划掉该岗。设计文档优先使用 Markdown 或 HTML，Word 与 Excel 在此仅作为文件引用。
3. 点击顶部项目名授权本地目录后，素材库可扫描文件并查看受限媒体。标签、任务字段都保存在账本里。网页启动时仅有项目快照，没有磁盘访问权。编辑前先打开目录，避免用旧快照覆盖修改。未授权时保存会下载 TSV。
4. 在「协作与改版」登记版本名、决策和任务 ID，选择保留、返工、取消或复核。改版记录只追加。重要的旧交付物请保留原文件和版本引用，任务字段更新不会自动备份二进制文件。详见[多 Agent 交接](docs/collaboration.md)。
5. 在「数据循环」按同一周期登记产出、转移、消耗。来源写 `@source`，消耗端写 `@sink`。例如每轮产出 10 点补给、远征消耗 8 点，净增 2。转换配方的两侧分别填写各资源的消耗和产出，并关联同一策划任务。检查按资源隔离，环内数量相等仍要能到达来源和消耗端。净增可能是刻意设计，需要策划确认。

## 导出与协作

静态 HTML 可供内部评审，可编辑 HTML 包含全部任务数据和离线 Web 应用。明确指定岗位时仅输出岗位表。输出文件必须尚不存在。示例使用全新的受管目录演示，对现有项目不会执行写入。

```powershell
. ./scripts/guard.ps1
$pm = (Get-Item ./build/pm/blackengine-PM.exe).FullName
$lease = New-BeRunCache
try {
    $root = $lease.FullName
    $base = @('--project',$root)
    $proposal = Get-Content ./pm/examples/harbor.json -Raw | ConvertFrom-Json
    $batch = "$root/request.jsonl"
    [IO.File]::WriteAllText($batch,($proposal | ConvertTo-Json -Depth 8 -Compress))
    Invoke-BeProcess $pm ($base + @('--pipe','--dry-run')) 20 -InputFile $batch
    Invoke-BeProcess $pm ($base + @('--pipe')) 20 -InputFile $batch
    Invoke-BeProcess $pm ($base + @('--agent','--owner','Atlas')) 20
    Invoke-BeProcess $pm ($base + @('--agent','--id','t5')) 20
    Invoke-BeProcess $pm ($base + @('--agent','--section','coordination')) 20
    Invoke-BeProcess $pm ($base + @('--role','design','--markdown','--out',"$root/design.md")) 20
    Invoke-BeProcess $pm ($base + @('--static','--out',"$root/review.html")) 20
    Invoke-BeProcess $pm ($base + @('--out',"$root/plan.html")) 20
} finally { Close-BeRunCache $lease }
```

- Agent 先读 [按需查询](docs/query.md)。`--agent` 返回摘要，`--owner`、`--role` 或 `--id` 隐式选择任务页。翻页时核对 revision。只有需要完整项目时才请求 `--json`。
- 用 [分组验收](docs/acceptance.md) 对照策划任务和外部实测结果。`--agent --section acceptance` 显示待测清单，传 `--results` 后按当前快照核对通过、失败和待验项。只有 `allReady=true` 表示整份清单通过。
- 从网页「导出项目」选择「Agent 改动清单」，给协作者一个带预期版本的 JSONL 文件。先审查操作和任务 ID，使用 `--pipe --dry-run` 读取预计摘要和 `nextRevision`。通过检查后使用原文件提交，回读摘要并按 ID 抽查。清单只记录字段变更，列表行顺序可能和浏览器视图不同。
- 输入为无 BOM 的 UTF-8，读到 EOF 后逐行处理。每行含 `expect` 和 `ops`，最多 128 个操作、65536 字节，整次输入最多 1 MiB。一次事务对应一行。某行失败会停止，之前已经成功的行仍保留。预检各行独立读取当前磁盘版本。退出码 2 表示请求或数据错误，3 表示版本或保存冲突，需重新读取和核对后再试。
- 同一台机器上的原生 CLI 与编辑器共用 Windows 会话锁。浏览器保存会在写入前后复核磁盘但无法取得该锁。有多个写入者时请统一经原生管道提交。多个模型可各自作为调用方，模型调用、身份认证、跨机器锁与远程文件同步由外部系统负责。
- 账本最多 512 个任务、65536 个 UTF-8 字节。请按里程碑规划，避免把媒体塞进任务字段。项目标签不随玩家构建发布。评审 HTML、JSON 和 Markdown 仍含内部数据，请放在发行目录以外。详见[存储约束](docs/storage.md)、[数据格式](../editor/docs/project-board-format.md)和[发布边界](../docs/production-metadata.md)。

## Web 维护

`ui/model.mjs` 处理字段、依赖、TSV 和输入校验，`patch.mjs` 生成原生命令，`timeline.mjs`、`deliverables.mjs`、`flows.mjs`、`collaboration.mjs` 各自提供视图工厂。`controller.mjs` 管理页面、文件授权、状态及事件。模块通过显式参数共享函数，项目数据与目录通过 getter 获取。不要在业务模块的顶层访问 DOM。修改数据规则时同步更新 Wang 校验器并做双端往返验证。

`build.ps1` 逐个内联已列出的 ES 模块源文件，离线页面无需包管理器、开发服务器、远程脚本和网络。调试时可直接导入单个模块，页面入口由 `index.html` 装配。不要修改生成的 `build/pm/pm.html`。

## 测试

在工作区空闲时执行 `pwsh -NoProfile -File ./tools/be.ps1 pm test`。完整测试需要两个守护名额。额外执行 `pwsh -NoProfile -File ./pm/tests/verify.ps1 -OfflineUI` 可覆盖离线交互和浏览器改动清单的原生回读。UI 测试使用已安装的 Playwright Core 和本地无头 Chromium，可通过环境变量 `PLAYWRIGHT_CORE`、`CHROMIUM_BIN` 指定路径。目录授权与媒体数据由测试替身提供。
