# 内网远程构建与无窗口 CI/CD

BlackEngine 内置跨电脑构建机制：编辑器启动后自动拉起受限 HTTP 构建服务，内网其他电脑可用密码触发打包、查询任务与下载产物；同一份任务契约在无编辑器 CLI / CI 下直接执行，不需要启动图形窗口。

## 编辑器启动即服务

`scripts/editor.ps1` 启动编辑器前按 `<engine>/.be/remote-build.json` 拉起 `tools/remote-build.ps1 -Mode serve -OwnerPid <launcher pid>`，编辑器退出即停止并释放端口。缺省配置：

```json
{"format":"be.remote-build/1","enabled":true,"bind":"0.0.0.0","port":6571,"password":"root","token":"","allowLan":true}
```

- **默认密码为 `root`**，仅适用于可信内网；启动输出一次明确告警。生产内网请通过 `be remote config -Password <自定义密码>` 或配置文件修改，也可设置可选 `token`。
- 独立启动 `be remote serve` 默认仅绑定 `127.0.0.1`；绑定非回环地址需配置 `allowLan=true` 或 `-AllowLan`。
- 服务与产物均不包含凭据；不要将密码写入工程源码、导出包或发布清单。

## HTTP 契约（`be.remote-build/1`）

| 方法 | 路径 | 鉴权 | 说明 |
| --- | --- | --- | --- |
| `GET` | `/health` | 免鉴权 | 最小存活信息与版本号 |
| `GET` | `/info` | Basic / Token | 平台、任务数 |
| `GET` | `/jobs` | Basic / Token | 最近 64 个任务 ID |
| `POST` | `/jobs` | Basic / Token | 提交受限任务，返回 `202` + `id` |
| `GET` | `/jobs/<id>` | Basic / Token | `queued -> running -> succeeded\|failed`、`code`、`message`、`sha256`、`artifact` |
| `GET` | `/jobs/<id>/log` | Basic / Token | 有界日志（≤16 KiB） |
| `GET` | `/jobs/<id>/artifact` | Basic / Token | `307` 重定向到一次性令牌二进制下载端点，附带 `X-Artifact-Sha256` |

鉴权使用 HTTP Basic（`root:<password>`，恒定时间比较）或 `X-Build-Token`。请求体上限 64 KiB，仅接受精确白名单路由与 `GET`/`POST`，拒绝 `..`、未知字段、脚本路径与命令字符串。

任务请求示例：

```json
{"action":"pack","target":"windows-x64","version":"0.4.2"}
{"action":"plan","target":"macos-arm64"}
{"action":"project","target":"web","project":"/abs/path/to/project"}
```

`action` 仅允许 `plan`、`pack`、`project`、`verify`；`target` 仅允许已登记的发行/导出目标。任意 `script`、`command`、`argv` 字段会被拒绝（400）。

## CLI 与 CI 用法

```powershell
pwsh -NoProfile -File ./tools/be.ps1 remote config -Password mypass
pwsh -NoProfile -File ./tools/be.ps1 remote serve -AllowLan
pwsh -NoProfile -File ./tools/be.ps1 remote submit '{"action":"plan","target":"windows-x64"}'
pwsh -NoProfile -File ./tools/be.ps1 remote request -Path /jobs
pwsh -NoProfile -File ./tools/be.ps1 remote artifact -Job <id> -Out ./out.zip

# 无编辑器 CI/CD（与远程 worker 共用 src/tools/BuildCli.wang）
pwsh -NoProfile -File ./tools/be.ps1 ci plan --target windows-x64
pwsh -NoProfile -File ./tools/be.ps1 ci pack --target macos-arm64
pwsh -NoProfile -File ./tools/be.ps1 ci project --target web --project <工程>
```

所有 CLI 输出单行 JSON，退出码固定：`0` 成功 / `2` 参数或请求非法 / `3` 平台或策略拒绝 / `4` 构建失败 / `5` 网络或更新失败。真实打包严格校验宿主平台，不匹配时显式报错，不静默降级或产出占位包。

## 模块与验证

- 纯 Wang：`src/tools/RemoteBuildProtocol.wang`（配置/认证/白名单/校验）、`src/tools/RemoteBuildServer.wang`（HTTP 服务）、`src/tools/RemoteBuildClient.wang`（HTTP 客户端）、`src/tools/BuildCli.wang`（CI/任务执行）。
- Shell 入口：`tools/remote-build.ps1`、`tools/be-build.ps1`、`tools/remote-build-artifact.ps1`（二进制产物一次性令牌下载）、`tools/remote-build-io.ps1`（有界哈希）。
- 回归：`pwsh -NoProfile -File ./tools/test-remote-build.ps1` 与 `-FullPack`（回环、认证、白名单、异步任务、63 MiB 产物下载与 SHA-256、owner 退出释放端口）。
