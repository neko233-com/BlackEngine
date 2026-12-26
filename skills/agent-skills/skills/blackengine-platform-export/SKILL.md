---
name: blackengine-platform-export
description: 导出与发布 BlackEngine 工程：Windows（WGL/D3D12）、Android（APK/AAB）、iOS 源码导出、Web WebGPU、微信/抖音/TapTap 小游戏；平台模块（platforms/<id>/module.json、platform-skills 覆盖、platformModules 开关、生命周期回调）、签名更新（BE4/applicationId）、SDK 宏（SDK_*）与本地 CDN。用于打包、平台能力确认、发布与更新。
license: MIT
metadata:
  author: neko233-com
  version: "0.1.0"
---

# BlackEngine 平台导出与发布

**Related skills:** `blackengine-project-setup`、`blackengine-testing`、`blackengine-save-data`、`device-adaptation`。

先读 `docs/platforms.md` 与 `docs/unity-parity.md`，把“编译通过 / 安装读回 / 真机实测”分开记录。源码导出不等于已安装或已签名发行。

## 1. 平台能力与入口

| 目标 | 命令 | 实测边界（以仓库最新文档为准） |
| --- | --- | --- |
| Windows x64 | `pwsh -NoProfile -File tools/player.ps1 windows -Project <p> [-GraphicsBackend d3d12|wgl] [-VerifyInstall]` | 原生 WGL/D3D12 打包、安装与读回已实测；未测驱动重置 |
| Android | `pwsh -NoProfile -File tools/player.ps1 android -Project <p> [-VerifyInstall] [-AppBundle]` | 原生 APK / AAB（`-AppBundle`）；MuMu 15 x86_64 实装验证过，ARM64 真机另验 |
| iOS | `pwsh -NoProfile -File tools/player.ps1 ios -Project <p>` | 输出 XcodeGen 源码包；未在 Apple 设备编译/签名/运行 |
| Web | `pwsh -NoProfile -File tools/player.ps1 web -Project <p>` | 浏览器 WebGPU（需 HTTP(S) 服务，不能双击 HTML）；与小游戏宿主不同 |
| 微信小游戏 | `tools/mini-game.ps1`（见 `docs/mini-games.md`） | 本地导出工程；IDE 与真机另验 |
| 抖音小游戏 | `tools/mini-game.ps1` 对应入口 | 仅 WebGPU；不得降级为 WebView/HTML |
| TapTap 小游戏 | `tools/mini-game-taptap.ps1`（见 `docs/taptap-minigame.md`） | `taptap.manifest.json` + `evidence/export.json` + `evidence/simulated-host.json`；`deviceVerified=false` |
| Linux / macOS | 平台模块元数据已注册 | 导出入口按平台文档/模块状态；未实测就写未实测 |

- 打包时 `-Project` 与 `-Scene/-Graph/-Texture/-Audio` 互斥；单传 `-Graph` 只有资源没有玩法。
- 目标目录默认 `dist/projects/<applicationId>/<target>/`；`applicationId` 来自 `player.settings.json` 且稳定，换 ID 等于新产品。
- 平台 SDK 仓库默认不下载；显式 `be sdk ensure <MACRO|all>`。宏定义在 `src/tools/SdkMacros.wang`，仓库清单 `tools/sdk-repos.json`。

## 2. 平台模块

- 元数据：`platforms/<id>/module.json`（`format: blackengine.platform-module/1`，`id`、`aliases`、`runtime: hybrid-aot+wanglib`、`callbacks`、`capabilities`、`skill`）。
- 内置技能：`platforms/<id>/SKILL.md`；相同内容也在官方技能包（本模块）的 `blackengine-<platform>` 技能里。
- 项目覆盖：`platform-skills/<id>/SKILL.md` 或 `blackengine.project.json` 的 `platformSkillOverrides.<id>`；开关：`platformModules.<id>`（对象/数组/布尔；显式 `false` 禁用并在导出时报错）。
- 生命周期：`register → load → resolveSkill → activate → ready`，停用触发 `deactivate`；项目可在 `platform-hooks/<id>.ps1` 定义导出期回调（抛错中止）。
- 导出时技能与 `platform-modules.json` 写入导出包；`-Materialize` 同时写项目 `.opencode/skills/`。查看：`tools/platform-modules.ps1`。
- 触摸/指针统一喂入 `packages/touch-framework`，不在宿主重复实现手势（见 `blackengine-input`）。

## 3. 签名更新与分发

- 资源热更：具名资源组（`docs/asset-graph.md`）、BE4 签名分块（`docs/bundles.md`、`player.settings.json` 身份绑定）、灰度与回滚。
- 发布：`tools/publish-bundle.ps1 -Project <p>`（整组）或 `-ApplicationId`（单通道）；绝不回退无域验签。
- 代码：发行包不加载任意远程代码；仅开发预览有可信代码热替换（见 `blackengine-gameplay-frame`）。
- 本地联调：`tools/be.ps1 serve`（`docs/hot-server.md`）——只用于本地 HTTPS/CORS/缓存/小游戏 `remote/` 资源联调。
- 自更新/回滚：`be update check|latest|<version>|rollback [--dry-run]`（`docs/self-update.md`）。
- 安全：AppID 不是令牌；密钥/证书/令牌不进仓库、导出包或日志。

## 4. 验证

```powershell
pwsh -NoProfile -File tools/test-platform-modules.ps1
pwsh -NoProfile -File tools/test-mini-game-taptap.ps1
pwsh -NoProfile -File tools/test-project-signatures.ps1
pwsh -NoProfile -File tools/test-bundle.ps1
pwsh -NoProfile -File tools/test-player-identity.ps1
pwsh -NoProfile -File tools/test-sdk-macros.ps1
pwsh -NoProfile -File tools/test-desktop-distribution.ps1
```

- 结论按目标分开写：源码导出 / 本地构建 / 模拟宿主 / IDE 工具 / 真机安装。
- 修改平台模块元数据或技能覆盖后跑 `tools/test-platform-modules.ps1`。
- 修改发行清单（`scripts/desktop-distribution.ps1`）后跑 `tools/test-desktop-distribution.ps1` 与 `tools/test-windows-release.ps1`。

## 5. 红线

- 不把“iOS 导出源码”说成 iOS 已编译/已上架。
- 小游戏不使用 WebView/HTML 降级；不把 WebGPU 内部实现当作原生 Metal 接口。
- 不跨平台借用另一平台的安装/GPU 证据。
- 不在未获授权时执行发布、上传商店、改线上配置或推送标签。
