# DCC / MCP 外围创作工具适配（AI 组）

分组标签：`AI`（与 `tags.csv` AI 组条目配套，本车道不写 tags.csv）。本组只提供外围创作工具的**连接边界与确定性契约**，不把第三方工具、模型或音频素材打进引擎与运行时包。

## 架构与外部依赖边界

```
用户自己的 Blender / vbuilder / Tripo / Suno 本地 MCP
        │  仅本地 stdio / http://127.0.0.1|localhost|[::1]
        ▼
pwsh 宿主 CLI：tools/dcc-blender.ps1、tools/mcp-adapters.ps1
        │  路径/链接/信封/暂存区校验；不存凭据；不静默降级
        ▼
纯 Wang 契约包（无进程、无网络、无文件访问）：
  packages/BlackEngine-DCC-Blender   GLB 导入边界 + jsonrpc/2.0 信封
  packages/BlackEngine-MCP-Tripo     .be-authoring/tripo/ 暂存 → 显式提升 assets/models/
  packages/BlackEngine-MCP-Suno      .be-authoring/suno/ 编辑器专用工作区，永不进运行时包
```

- **大型 3D 建模明确委派**给 `vbuilder` 或用户自己的 Blender MCP。引擎不内置 Blender，不内置模型素材；`tools/ensure-vbuilder.ps1` 是独立的 vbuilder 入口。
- **本地端点红线**：仅接受 `http://127.0.0.1`、`http://localhost`、`http://[::1]` 或本地 stdio 可执行文件。远端地址、用户认证信息、请求中的 `api_key` / `access_token` / `secret` / `password` / `authorization` 一律拒绝，仓库不保存任何凭据。
- **显式 blocked**：未配置端点返回 `ok:false, status:"blocked", reason:"[blocked] endpoint not configured"`；端点不可达返回 `[blocked] ... endpoint unavailable`。绝不把离线检查说成连接或建模成功，绝不声明 `hardwareVerified:true` / `modelSuccess:true`（`export` 仅在端点确认且目标文件为非空普通文件时才置 `modelSuccess:true`）。
- **资产边界**：Blender `export` 只接受规范化 `assets/**/*.glb|gltf`，逐段拒绝符号链接、`..`、反斜杠、冒号与控制字符；Tripo MCP 结果先落 `.be-authoring/tripo/`，显式提升后才可能进入 `assets/models/`；Suno 音频只落 `.be-authoring/suno/`，`RuntimeAssetAllowed` 恒为 `false`。任何 MCP 响应都不得把输出直接写进运行时 `assets/` 或声明 `autoAddToRuntime:true`。

## 可选快速安装（镜像加速）

`install` 都是**可选、显式**动作，绝不全局修改系统、不写凭据：

- `tools/dcc-blender.ps1 -Action install -InstallDir <绝对路径>`：要求显式 `-InstallDir`；在线时**必须**经 `tools/github-mirror.ps1 -Action Download` 走多通道镜像加速下载 Blender MCP addon，并校验文件大小与可选 `-ExpectedSha256`。`-Offline` 只验证该目录下已有的 Blender / addon。
- `tools/mcp-adapters.ps1 -Adapter tripo|suno -Action install -AllowInstall -InstallDir <绝对路径>`：没有 `-AllowInstall` 直接 `[blocked] install requires -AllowInstall`；有守卫时才经 `tools/github-mirror.ps1 -Action Download` 下载适配说明文件并校验。
- 若 `tools/github-mirror.ps1` 缺失或没有兼容的下载入口，直接 `[blocked] ... GitHub access refused (no bypass)`，禁止绕开镜像自行联网。

## 用户自改本地副本（不跟随上游 Git）

第三方适配器和插件允许由用户自己拉取、修改并长期维护，**不需要跟随上游 Git 仓库更新**，引擎也不会覆盖或校验其 `origin`：

- 两个 CLI 均支持 `-LocalCopy <目录>` 或环境变量 `BE_AI_LOCAL_COPY`（指向用户自己的本地副本）。
- 指定本地副本时：`install` 直接返回 `status:"local-copy-owned"` / `"local-copy-selected"`，跳过 GitHub 镜像下载与上游 fetch/pull；`detect` 与 `capabilities` 标记 `upstreamTracked:false, userEditable:true`。
- 本地副本为权威来源，用户改代码、改插件、改模型输出路径均不与上游同步；只有显式不带 `-LocalCopy` 的在线安装才走多通道镜像加速。
- 第三方服务真实握手、模型/音频生成与硬件读回**不作为引擎验证门槛**；出问题由用户直接改自己的本地副本即可。

## 命令入口

```powershell
pwsh -NoProfile -File ./tools/dcc-blender.ps1 -Action detect
pwsh -NoProfile -File ./tools/dcc-blender.ps1 -Action check
pwsh -NoProfile -File ./tools/dcc-blender.ps1 -Action status
pwsh -NoProfile -File ./tools/dcc-blender.ps1 -Action export -Project <绝对路径> -Target assets/models/hero.glb

pwsh -NoProfile -File ./tools/mcp-adapters.ps1 -Adapter tripo -Action capabilities
pwsh -NoProfile -File ./tools/mcp-adapters.ps1 -Adapter tripo -Action status
pwsh -NoProfile -File ./tools/mcp-adapters.ps1 -Adapter suno -Action capabilities
pwsh -NoProfile -File ./tools/mcp-adapters.ps1 -Adapter suno -Action status
pwsh -NoProfile -File ./tools/mcp-adapters.ps1 -Adapter tripo -Action validate -RequestFile <req.json> -ResponseFile <res.json>

pwsh -NoProfile -File ./tools/test-dcc-mcp.ps1
```

环境变量（仅本地）：`BE_BLENDER_MCP_URL`、`BE_BLENDER_MCP_CMD`、`BE_BLENDER_MCP_ARGS`、`BE_BLENDER_MCP_CONFIG`、`BE_BLENDER_EXE`、`BE_BLENDER_PATH`、`BE_MCP_TRIPO_URL`、`BE_MCP_SUNO_URL`。

## 实测与未验证边界

- Headless 门禁：`pwsh -NoProfile -File ./tools/test-dcc-mcp.ps1`，33 项全绿（3 个包各 `package-graph`、`check --ownership`、VM `--strict`、native `--strict --native` 共 12 项；`dcc-blender` detect/check/status/export 路径守卫/offline install/本地副本 共 7 项；`mcp-adapters` tripo+suno 的 capabilities/status/validate 正反例/install 守卫/本地副本 共 14 项）。编译器为 `../wang/target/release/wang`（`Get-Wang` 解析）。
- 已验证：纯 Wang 信封校验与命名规则、CLI 离线 detect/capabilities/status/validate、显式 `[blocked]` 状态、路径穿越与凭据拒绝。
- **未验证（不得宣称支持）**：本机 Blender 与 Blender MCP 插件是否存在、Blender addon 在线镜像下载/安装、Tripo 与 Suno 真实的本地 MCP 服务握手、实际 3D 模型或音频生成质量、GPU / 硬件读回、Editor 中导入与播放联调。以上需要用户提供本地端点及素材后按平台另行验收；当前 `hardwareVerified:false`、`modelSuccess:false`（离线路径）。
