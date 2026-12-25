## Context

现有 `scripts/pack.ps1` 负责 Windows x64 发行 ZIP/MSI，`tools/player.ps1` 负责游戏玩家多端导出，`tools/desktop-distribution.ps1` 已支持 `windows-x64`、`macos-arm64`、`linux-x64` 目录计划。内置服务有 `tools/hot-server.mjs`（默认仅回环）和 `tools/serve-sync.ps1`（回环 HttpListener）；编辑器由 `scripts/editor.ps1` 统一拉起。Wang 已提供 `Net.TcpListen` / `Net.TcpAccept` / `Net.TcpRecv` / `Net.TcpSend` / `Net.SetTimeout` / `Net.LocalAddr` / `Net.Close` 与 `Sys.Exec`。

## Decisions

1. **传输层纯 Wang，shell 只做入口**：`src/tools/RemoteBuildServer.wang` 实现受限 HTTP/1.1（GET/POST，固定路由，单线程 + 每条连接 2s 读超时，请求体上限 64 KiB，响应上限 16 MiB，不解析目录路径）；pwsh `tools/remote-build.ps1` 仅负责编译缓存、启动/停止进程与作业轮询。
2. **任务异步排队、工作进程与 HTTP 分离**：`POST /jobs` 只校验并落盘 `request.json`，立即返回 202 + job id；pwsh worker 周期扫描 `queued` 作业并调用 `tools/be-build.ps1 -Job <dir>`，后者运行纯 Wang `src/tools/BuildCli.wang`，通过固定 argv 调用受信 `scripts/pack.ps1` / `scripts/pack-universal.ps1` / `tools/player.ps1`，绝不执行请求携带的脚本或 shell 字符串。
3. **编辑器启动默认开启，显式告警**：`scripts/editor.ps1` 启动编辑器前按 `<engine>/.be/remote-build.json` 拉起服务；缺省 `enabled=true`、`bind=0.0.0.0`、`port=6571`、`password=root`、`allowLan=true`（仅内网）。首次或默认密码启动时输出一次明确告警。独立 `be remote serve` 默认绑定 `127.0.0.1`，非回环需 `-AllowLan`。服务带 `-OwnerPid`，编辑器退出即停止并释放端口。
4. **认证恒定时间比较**：支持 HTTP Basic（`root:<password>`）与 `X-Build-Token`（可选 token），解码 Base64 后按定长逐字符比较；失败统一 401 + `WWW-Authenticate`，`GET /health` 免认证仅返回最小存活信息，其余全部需要认证。
5. **CI/CD 与远程任务同契约**：`tools/be-build.ps1` 接受 `-Job <dir>` 或直接 `-Action plan|pack|project|verify -Target ...`；远程 worker、CI 命令行与本地手动调用走同一份 `BuildCli.wang` 校验与报告，退出码 0 成功 / 2 参数或认证错误 / 3 平台或策略拒绝 / 4 构建失败 / 5 网络或更新失败。
6. **更新与回滚绝不自动触发**：`be update check` 只读 GitHub Release API，按平台路线选出资产与 SHA-256 并输出单行 JSON，不下载、不写盘；`be update latest` / `be update <version>` / `be rollback [version]` 需显式调用，下载校验后写入 `.be/update/staging`，检查无运行中的编辑器/构建进程，再把当前版本记录到 `.be/update/history.json` 并原子替换安装目录；`rollback` 优先使用本地备份，缺失时可按版本从 GitHub 拉取。
7. **平台路线**：Windows x64 与 macOS arm64 为一等路线并纳入发行 ZIP 计划；Linux x86_64/arm64 代码路线保留，本轮不做验证、不产出发布包、不进 CI 矩阵。

## Verification Focus

- 纯函数与协议单测：请求校验、密码校验、Base64、SHA-256 计算、平台路由选择、状态转移（VM + native）。
- 回环 HTTP 集成：默认密码 `root`、错误密码 401、自定义密码、`/health`、`/info`、`POST /jobs`、`GET /jobs/<id>`、日志与产物下载、owner 退出释放端口。
- 无窗口 CI：plan 在 macOS arm64 可运行；真实 Windows x64 打包仅在 Windows x64 宿主可运行，其他平台必须返回明确策略拒绝而非静默降级。
- 更新 CLI：GitHub API 走本地 mock 服务验证平台资产选择、哈希不匹配拒绝、rollback 历史恢复；不访问真实用户安装目录。
