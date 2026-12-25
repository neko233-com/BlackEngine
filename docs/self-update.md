# 引擎自更新与回滚（CLI）

`be update` 提供显式检查更新、更新到最新/指定版本与回滚。**绝不自动更新**：`check` 只读查询 GitHub Release，下载与安装仅在用户显式执行 `latest` / `<version>` / `rollback` 时发生。

## 命令

```powershell
pwsh -NoProfile -File ./tools/be.ps1 update check                 # 只读检查，输出路线与 SHA-256
pwsh -NoProfile -File ./tools/be.ps1 update latest --dry-run      # 只打印计划，不写盘
pwsh -NoProfile -File ./tools/be.ps1 update latest                # 更新到最新发行版
pwsh -NoProfile -File ./tools/be.ps1 update 0.4.3                 # 更新到指定版本
pwsh -NoProfile -File ./tools/be.ps1 update rollback              # 恢复上一版本（优先离线备份）
pwsh -NoProfile -File ./tools/be.ps1 update rollback 0.4.2        # 恢复到指定版本
```

可选参数：`--install-root <DIR>`（默认 `BE_INSTALL_ROOT` 或当前目录）、`--api <URL>`、`--release-base <URL>`、`--sums <URL>`（便于自检与内网镜像）。

## 平台路线

| 平台 | 资产名 | 本轮状态 |
| --- | --- | --- |
| Windows x64 | `blackengine-<version>-windows-x64.zip` | 完整路线，CI 与发行包验证 |
| macOS arm64 | `blackengine-<version>-macos-arm64.zip` | 完整路线，Apple Silicon 发行包验证 |
| Linux x86_64 / arm64 | `blackengine-<version>-linux-<arch>.zip` | 代码路线保留；本轮不做打包与验证，`check` 只报告 `packaged=false,verified=false`，默认拒绝安装 |

## 安全与恢复

- 按平台自动选择 GitHub Release 资产，SHA-256 来自 Release 资产 digest 或 `SHA256SUMS.txt`；`tools/update-transport.ps1` 下载后先校验再发布临时文件，Wang 核心复核 digest，不匹配则删除暂存并保持安装目录不变（退出码 5）。
- 安装前检查目标安装目录内无运行中的 `BlackEngine-Editor` / `blackengine` 进程；不终止用户常驻进程或其他会话的模拟器实例。
- 安装时先把当前文件备份到 `.be/update/backups/<previous-version>`，写入 `.be-update.json` 与 `history.json`；`rollback` 优先离线恢复备份，备份缺失时按版本从 GitHub 校验下载。
- GitHub 令牌仅从 `BE_GITHUB_TOKEN` 环境变量读取；不写入工程、导出包或发布清单。

## 实现与验证

- 纯 Wang：`src/tools/SelfUpdate.wang`（检查、路线、哈希策略、历史、回滚）+ `src/tools/RemoteBuildProtocol.wang`。
- Shell 入口：`tools/update-transport.ps1`（TLS 下载、ZIP 解压、进程预检、备份/恢复）。
- 发行 ZIP 路线：`scripts/pack-universal.ps1` 复用 `Get-BeDesktopPlan` 与 `tools/desktop-distribution.ps1 -Action Stage`，逐条目 SHA-256 读回；`scripts/pack.ps1` 保持 Windows x64 原行为。
- 回归：`pwsh -NoProfile -File ./tools/test-self-update.ps1`（本地回环 GitHub mock，覆盖 check、dry-run、install、离线 rollback、哈希不匹配拒绝）。
