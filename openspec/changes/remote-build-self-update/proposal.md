## Why

BlackEngine 目前打包依赖本机图形编辑器或分散的 pwsh 脚本；编辑器启动后没有内网远程构建入口，CI 机器也无法在不启动编辑器的情况下用统一契约执行打包；发行版没有自带「检查更新 / 更新到指定版本 / 回滚」命令行能力。用户需要类似 Unity/UE 的跨电脑构建体验，同时保持引擎纯 Wang、无自动更新、显式授权和哈希校验。

## What Changes

- 新增内置远程构建服务（纯 Wang HTTP/1.1，受管 pwsh shell 入口）：编辑器启动时默认拉起，供内网其他电脑通过 HTTP 提交受限构建任务、查询状态与下载产物；默认密码 `root`，可通过配置或启动参数设置密码，禁止目录遍历与任意脚本执行。
- 新增统一无窗口 CI 打包入口 `be ci` / `be remote` / `tools/be-build.ps1` + 纯 Wang `src/tools/BuildCli.wang`：同一份任务契约在编辑器远程服务与无编辑器 CLI/CI 下执行；输出单行 JSON、稳定退出码，复用 `Get-Wang` 与受管构建缓存。
- 新增自带版本管理命令 `be update check|latest|<version>|rollback [version]` + 纯 Wang `src/tools/SelfUpdate.wang`：绝不自动更新；`check` 只查询 GitHub Release 并给出平台路线与哈希；显式 `latest`/`update <version>`/`rollback` 下载、校验 SHA-256、原子替换并保留历史备份以支持离线回滚。
- 新增跨平台发行包路线 `scripts/pack-universal.ps1`：Windows x64 与 macOS arm64 为完整自动化路线；Linux x86_64/arm64 代码路线可用，但本轮不做验证和打包。

## Capabilities

### New Capabilities

- `remote-build-service`: Editor-startup intranet HTTP build service with password auth, allowlisted job actions, job status/log/artifact download, and owner lifecycle.
- `headless-build-cli`: Shared CI/CD headless build and job execution contract usable without starting the Editor.
- `self-update-cli`: Explicit check / install / rollback version manager with GitHub release route selection and SHA-256 verification.

### Modified Capabilities

- `desktop-distribution`: Adds `windows-x64`, `macos-arm64`, `linux-x64` universal ZIP artifact route (Linux unverified/pack-deferred this round).

## Impact

- 新增 `src/tools/RemoteBuildProtocol.wang`、`src/tools/RemoteBuildServer.wang`、`src/tools/BuildCli.wang`、`src/tools/SelfUpdate.wang` 及对应 `@Test` 单测。
- 新增 `tools/be-build.ps1`、`tools/remote-build.ps1`、`scripts/pack-universal.ps1`；修改 `tools/be.ps1`、`scripts/editor.ps1`、`docs/interface-lock.md`、`docs/windows-release.md`、`docs/desktop-distribution.md`、`README.md`。
- 配置与状态写入 `<engine>/.be/remote-build/`、`dist/` 与用户可配置的独立安装目录；不改动用户工程场景、素材与既有打包产物。
- 默认密码 `root` 仅为内网便利默认值，文档显式告警并要求内网可信环境或自定义密码；凭据不写入工程或导出包。
