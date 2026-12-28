# 内网远程构建与无窗口 CI/CD

桌面编辑器默认只做本机构建，不安装 Worker，不随编辑器启动任何远程构建服务。已有的 `.be/remote-build.json` 也不会触发编辑器自动启动服务。

## 按需使用项目 Worker

打开 **Build Config → 管理 Worker → 复制 Agent 部署指引**。目标机 Agent 按需运行 `tools/config-worker.ps1 -ApplicationId <原工程包标识> -PrepareOnly`。启动时去掉 `-PrepareOnly` 并从构建机密钥管理器提供令牌。项目 Worker 只在回环地址监听，默认端口 6572。编辑器通过已登记的 HTTPS 地址同步缺失的代码与资源块，无需 SSH 或构建机上的游戏仓库。详见[源码与变体](../editor/docs/desktop-review.md#源码与变体)及[部署与注册](../editor/docs/desktop-review.md#注册和管理构建-worker)。

## 独立 CI 服务

下文描述源码版单独提供的通用 CI 服务。它与绑定工程的 Worker 分开，使用端口 6571。`be remote` 只查询配置，未配置时不会创建文件。缺省值如下。

```json
{"format":"be.remote-build/1","enabled":false,"bind":"127.0.0.1","port":6571,"password":"root","token":"","allowLan":false}
```

- 通过 `be remote config --password <自定义密码>` 或独立配置文件修改旧版默认密码。
- 显式执行 `be remote serve --bind 127.0.0.1` 可单独启动 CI 服务。非回环监听要求显式指定绑定地址、`--allow-lan` 和非默认密码，旧配置中的全网卡地址不会自动生效。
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
pwsh -NoProfile -File ./tools/be.ps1 remote config --password $env:BE_CI_PASSWORD
pwsh -NoProfile -File ./tools/be.ps1 remote serve --bind 127.0.0.1
pwsh -NoProfile -File ./tools/be.ps1 remote submit '{"action":"plan","target":"windows-x64"}'
pwsh -NoProfile -File ./tools/be.ps1 remote request --path /jobs
pwsh -NoProfile -File ./tools/be.ps1 remote artifact --job <id> --out ./out.zip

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
