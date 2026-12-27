# 编辑器本机诊断日志

Agent 默认只需要读取当前 `editor.log` 的最后 20 行。从引擎根目录运行以下命令，不会启动编辑器、编译项目或读取项目代码。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 editor log
pwsh -NoProfile -File ./tools/be.ps1 editor log --tail 10 --skip 20
pwsh -NoProfile -File ./tools/be.ps1 editor log --archive 1 --tail 10
```

返回单行 JSON。文件名在 `file`，`lines` 按时间从早到晚排列，`hasOlder` 表示文件内还有更早的记录。`--tail` 可选 1–200，`--skip` 从末尾跳过 0–10000 行。只有显式指定 `--archive 1` 至 `7` 时才会读归档，1 最新。缺少日志时返回空列表。写入期间翻页的起点随文件末尾移动。

## Game 启动

- 默认在编译成功并确认新玩家启动后，将上一份非空日志滚到 `editor.1.log`。新的 `editor.log` 从 `play`、`duo` 或 `live` 事件开始。
- 内嵌单人预览等待玩家就绪，双开等待两席都就绪。独立 Play、Live 和 Code Live 校验子进程归属、程序路径和运行状态。同一局内切换标签、暂停、恢复、热重载或重开单席都不会重复换卷。
- 编译失败、取消或校验未通过不会触发新局换卷。界面 Console 仍可用滚轮和 Page Up / Page Down 查看历史。成功启动时只清除本次构建前的行，保留本次编译输出、警告和搜索设置。
- 磁盘日志只保留本机时间、进程号和白名单事件，不含项目路径、命令行或 Console 正文。完整编译错误看 Console。日志仅在本机使用，不上传。

## 文件和轮转

所有项目共用当前账号的编辑器日志目录。设置了 `LOCALAPPDATA` 时使用其下的 `BlackEngine/Editor/logs`。macOS 默认使用 `~/Library/Application Support/BlackEngine/Editor/logs`。Linux 默认使用 `$XDG_STATE_HOME/BlackEngine/Editor/logs`，未设置时从 `~/.local/state` 开始。

除新局启动外，追加后将超过 5 MiB 或上次写入日期与本地今天不同时也会换卷，最多保留 7 份归档。没有后台轮转任务。Windows 用独占的 `writer.lock`，macOS 和 Linux 对目录加非阻塞文件锁。写入不安全、锁被占用或不可写时跳过该次记录，编辑器继续运行。

## 复验

```powershell
pwsh -NoProfile -File ./tools/be.ps1 unit journal console console_interactions play_reload
pwsh -NoProfile -File ./editor/tests/journal.ps1
```

集成检查用隔离目录和一次性项目验证轮转、分页、并发写入、链接拒绝、失败保留以及两席分批就绪。工作区测试直接驱动启动状态，不执行游戏。
