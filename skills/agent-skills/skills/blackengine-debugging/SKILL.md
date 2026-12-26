---
name: blackengine-debugging
description: 诊断与修复 BlackEngine 故障：Preview conflict 与修订冲突、E_BORROW_ESCAPE、outside_scope / cacheVerified、engine source required、模块裁切失败、Player 构建/导出失败、WebGPU/小游戏/Android/iOS 平台边界错误、工具链解析与常见退出码（0/2/3）。用于报错定位、失败复现与收集证据。
license: MIT
metadata:
  author: neko233-com
  version: "0.1.0"
---

# BlackEngine 故障诊断

**Related skills:** `blackengine-testing`、`blackengine-editor-agent`、`blackengine-platform-export`。

顺序：**保留现场 → 复现 → 读结构化错误 → 定位层 → 最小修复 → 回归**。不要先猜着改。

## 1. 第一手信息

```powershell
pwsh -NoProfile -File ./tools/be.ps1 status
pwsh -NoProfile -File ./tools/be.ps1 doctor --context
pwsh -NoProfile -File ./tools/be.ps1 editor inspect <p> agent
pwsh -NoProfile -File ./tools/be.ps1 editor inspect <p> game
```

- 大多数 `be` / Editor 命令成功输出单行 JSON（含 `schema`、`ok`）；失败给退出码：
  - `0` 成功；`2` 参数/字段非法；`3` 修订/版本冲突（`Preview conflict` / `Revision conflict`）。
- 在 PowerShell 里调用用 `try/catch`；原生退出码可从 `$_.Exception.Data['BlackEngine.EditorExit']` 读取。
- 不要清空用户修改、重装工具或切换编译器来“碰运气”。

## 2. 症状 → 原因 → 处理

| 症状 / 错误 | 常见原因 | 处理 |
| --- | --- | --- |
| `Preview conflict` / `Revision conflict`（退出码 3） | 文件在 preview 与 patch 之间被改动 | 重新 `inspect` 取 `revision` → 重新 `preview` → 用新 `nextRevision` 再 `patch`；不要重放旧参数 |
| `E_BORROW_ESCAPE` | 旧 Frame API v1 玩法返回列表/借用 | 按 `docs/frame-api.md` 升级到 v2 原位更新；见 `blackengine-gameplay-frame` |
| `outside_scope: project` / `cacheVerified=false` | 工程在引擎目录树外 / 缓存不在允许范围 | 在引擎内工作或设 `WANG_HOME`；不要把未知来源包当已验证 |
| `engine source required: <pkg>` | 仅装了发行版，预览路径包需要引擎源码 | 用源码 checkout 或在完整安装版使用内置工具；不要手造同名目录冒充 |
| 模块 `verify` / `check-update` 失败 | 缺锁、被裁模块仍被引用、候选与基础包不兼容 | 读 JSON 中具体错误项；`be modules plan` 重新规划；见 `docs/player-modules.md` |
| `gameplay` 入口缺失 | `blackengine.project.json` 声明了 gameplay 但文件不存在 | 补齐入口或移除声明；不会静默回退旧演示 |
| `Get-Wang` 找不到/版本不符 | `WANG_EXE` 或兄弟仓路径错误 | 显式设 `WANG_EXE` 指向当前 Wang Release；不要改用 debug/PATH 其他版本 |
| Web 构建双击 HTML 无画面 | 需要 HTTP(S) 服务与 WebGPU/Edge | 走本地服务；见 `docs/webgpu-web-validation.md` |
| iOS 构建“成功”但无法运行 | 仅导出 XcodeGen 源码包 | 需 macOS + Xcode 编译签名；见 `docs/project-gameplay.md` 边界 |
| 小游戏宿主报错/黑屏 | 宿主 WebGPU/WebGL2 差异、IDE 与真机差异 | 走 `docs/mini-games.md`、`tools/wechat` 验证脚本；不降级 WebView |
| `dirty-worktree-pull-skipped` | 兄弟仓有未提交修改，自动拉取跳过 | 先处理本地修改；不要强制 reset |
| 输入/物理确定性不一致 | 读到墙钟/随机、浮点权威状态、输入未在 tick 边界 | 见 `blackengine-wang-patterns`、`blackengine-physics` |

## 3. 按层缩小范围

1. **工具链**：`scripts/test-wang-resolver.ps1`、`be status`、`be doctor --context`。
2. **源码**：`wang check <file>` → `wang test tests/<file>.test.wang -j 1`（先 VM 再 `--native`）。
3. **模板/工程**：`templates.ps1 -Action Info -Project <p>` → `-Action Check` → `-Action Test`。
4. **清单/发行**：`tools/test-desktop-distribution.ps1`、`tools/test-windows-release.ps1`、`tools/test-platform-modules.ps1`。
5. **平台**：按 `docs/windows-player.md`、`docs/android-player.md`、`docs/webgpu-web-validation.md`、`docs/mini-games.md` 的定向脚本。
6. **GPU 画面**：先读回/哈希，再对比截图；写明后端与硬件。

## 4. 诊断辅助

- `pwsh -NoProfile -File tools/read-scene.ps1 <scene> -InspectActors|-InspectModels` 查场景与 actor。
- `pwsh -NoProfile -File tools/read-graph.ps1 <graph> -Inspect|-Impact <id>` 查资源图影响。
- `be editor inspect <p> scene --query <text> --limit N` 定位节点；`--node ID --expect REV` 读详情。
- `docs/frame-debugger.md`、`docs/performance-debugger.md`、`docs/audio-diagnostics.md`、`docs/physics-debug.md`、`docs/scene-gpu.md` 是对应子系统的诊断入口。
- 复现脚本放在受管目录；失败输出保留（退出码、JSON、截图路径）。

## 5. 修复原则

- 先加/改一个能复现失败的测试，再改实现。
- 显式拒绝优于静默降级；不要为了“让它过”跳过校验、删断言或换平台结论。
- 修复后跑：失败用例 → 相邻回归 → 受影响的 `tools/test-*.ps1`。
- 汇报：命令、退出码、关键输出尾部、根因、修复点、已复验与未复验项。
