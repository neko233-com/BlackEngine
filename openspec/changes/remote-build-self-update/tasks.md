## 1. 协议与纯 Wang 核心

- [x] 1.1 `src/tools/RemoteBuildProtocol.wang`：扁平 JSON 严格解析、默认密码 `root` 与恒定时间认证、任务白名单校验、平台路线与 SHA256SUMS 解析；`wang test` VM 与 native 双端 3/3 通过。
- [x] 1.2 `src/tools/RemoteBuildServer.wang`：受限 HTTP/1.1 服务、异步任务落盘、日志读取、307 一次性令牌产物重定向；`wang check --ownership` 通过。
- [x] 1.3 `src/tools/RemoteBuildClient.wang`：纯 Wang HTTP 客户端；`wang check --ownership` 通过。
- [x] 1.4 `src/tools/BuildCli.wang`：CI/远程共用任务执行契约、固定 argv 调用受信脚本、产物 SHA-256 写回；`wang check --ownership` 通过。
- [x] 1.5 `src/tools/SelfUpdate.wang`：只读 check、显式安装、离线回滚、哈希校验与历史；`wang check --ownership` 通过。

## 2. Shell 入口、编辑器与打包路线

- [x] 2.1 `tools/be-build.ps1`、`tools/remote-build.ps1`、`tools/remote-build-artifact.ps1`、`tools/remote-build-io.ps1`、`tools/update-transport.ps1`：受管进程、worker、二进制产物下载、TLS 与备份恢复。
- [x] 2.2 `tools/be.ps1` 新增 `be ci`、`be remote`、`be update`；`scripts/editor.ps1` 编辑器启动默认拉起远程构建服务并随编辑器退出停止。
- [x] 2.3 `scripts/pack-universal.ps1`：Full desktop 计划与 macos-arm64 ZIP 逐条目 SHA-256 读回；Linux 仅 `-Plan`。

## 3. 文档与接口契约

- [x] 3.1 `docs/remote-build.md`、`docs/self-update.md`、`docs/interface-lock.md` 追加 `be.remote-build/1`、`be.ci/1`、`be.update/1`。
- [x] 3.2 `openspec validate remote-build-self-update --strict --no-interactive` 通过。

## 4. 验证

- [x] 4.1 macOS arm64 宿主：`pwsh -NoProfile -File ./tools/be.ps1 ci plan --target windows-x64` 与 `--target macos-arm64` 返回 `code=0`；`ci pack --target linux-x64` 返回 `code=3` 明确策略拒绝。
- [x] 4.2 macOS arm64 宿主：`pwsh -NoProfile -File ./tools/be.ps1 ci pack --target macos-arm64` 产出 `dist/blackengine-0.4.2-macos-arm64.zip` 与 SHA-256 `c5006d105b77387dd9ea5e9a09a38d41b529fb669e0541f8aa033208359f3c98`。
- [x] 4.3 macOS arm64 宿主：`pwsh -NoProfile -File ./tools/test-remote-build.ps1` 与 `-FullPack` 通过（默认/错误密码、token、白名单、路径穿越、异步任务、63 MiB 产物下载与 SHA-256、owner 退出释放端口）。
- [x] 4.4 macOS arm64 宿主：`pwsh -NoProfile -File ./tools/test-self-update.ps1` 通过（本地 GitHub mock 的 check、dry-run、install、离线 rollback、哈希不匹配拒绝）。
- [x] 4.5 `pwsh -NoProfile -File ./tools/test-sdk-macros.ps1`、`pwsh -NoProfile -File ./tools/test-mini-game-taptap.ps1`、`pwsh -NoProfile -File ./tools/test-team-voice.ps1` 全部通过（并行车道集成）。
- [ ] 4.6 Windows x64 宿主真实 `ci pack --target windows-x64` 与 MSI（本轮在 macOS arm64 未验证）。
- [ ] 4.7 真实 GitHub Release 网络更新与安装（本轮仅回环 mock 验证，未触碰用户安装目录）。
- [ ] 4.8 编辑器前台启动后由局域网另一台电脑实际触发打包（无窗口契约已验证，跨物理机器未验证）。
EOF