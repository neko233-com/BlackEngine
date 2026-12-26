---
name: blackengine-ui
description: 开发 BlackEngine UI 框架（Canvas、锚点/偏移、HBox/VBox 布局组、字形缓存、命中检测、脏标记合批、虚拟列表），使用 ui-presets 预设（小地图、状态条、背包）、动态字体与 i18n，做 UI 验证与 canvas 截图验收。用于 HUD、菜单、背包界面、文字与本地化。
license: MIT
metadata:
  author: neko233-com
  version: "0.1.0"
---

# BlackEngine UI 框架与界面

**Related skills:** `blackengine-gameplay-frame`、`device-adaptation`、`chinese-game-copy`、`blackengine-testing`。

本引擎的 UI 系统叫 **UI framework / UI 框架**（不叫 UGUI）。核心能力：Canvas、锚点/偏移、HBox/VBox/布局组、5×7 点阵与动态 TTF/OTF 字形缓存、命中检测、脏标记合批（相邻兼容几何与字形一批，整屏可 1 draw call）、虚拟列表、事件分发。

## 1. 先读现场

- 现有界面在 `src/ui/`、`assets/*.canvas`、`packages/ui-presets`、`packages/i18n`、`packages/text-animation`。
- 文档：`docs/ui.md`、`docs/ui-presets.md`、`docs/ui-validation.md`、`docs/canvas-testing.md`、`docs/canvas-system.md`、`docs/canvas-assets.md`、`docs/world-canvas.md`、`docs/dynamic-font.md`。
- 其它引擎的界面代码（Godot Control、Unity UGUI 等）不能直接搬；按本引擎的 Canvas API 重写。

## 2. 布局规则

- HUD 与窗口用锚点/偏移/布局组适配，不把控件坐标固定到单一分辨率。默认工程 1920×1080 横屏；只有用户要求时才做竖屏/多方向（`device-adaptation`）。
- 间距、字号、颜色走主题/预设/数据表；可因主题或稀有度变化的值放数据或 token，不散写魔法数。
- 文本：默认跟随系统 UI 语言；至少覆盖简体中文、繁体中文、英文并声明回退；用最终语言与字体实测换行、截字、放大。
- 中文界面文案遵循 `chinese-game-copy`：少用装饰性 `·`、不写模板腔、数字用自然写法、稀有度以颜色/视觉状态表达。

## 3. 预设与库

| 能力 | 入口 | 说明 |
| --- | --- | --- |
| 小地图、生命/能量条、稀疏背包、RGB8 绘制函数 | `packages/ui-presets`（`docs/ui-presets.md`） | 不依赖窗口/文件系统；应用持有状态并读可见范围/投影 |
| 本地化 / 复数 / 回退 / 字体栈 / 热更 | `packages/i18n`、`blackengine-i18n` | BCP47 规范化、占位符转义、覆盖诊断 |
| 文字动画（打字机、波浪、抖动、淡入等） | `packages/text-animation` | 按绝对 tick 采样；宿主不读时钟 |
| 动态字体 | `docs/dynamic-font.md` | TrueType glyf / OpenType CFF1、cmap 4/12、抗锯齿缓存、字距/连字 |
| 虚拟列表 | `docs/ui.md` | 行复用、`scroll_to_index` 对齐、滚动视图输入与裁切 |

引入预设库用工程 `wang.toml` 路径依赖（或 `be package plan <project> ui` 预览），不要复制库源码。

## 4. 虚拟列表与滚动

- 固定/变高行都用复用池；行数变化时正确处理高度缓存、滚动夹紧与空列表复位。
- 列表滚动/惯性/拖动/滚轮输入在 `ScrollView` 与虚拟列表之间有明确归属；非法输入（NaN、越界）必须拒绝且不破坏当前偏移。
- 视口折叠时解除行绑定、保留位置并停止惯性；恢复后重绘。
- 验证用 `tests/CanvasSystem.test.wang`、`tests/VirtualList.test.wang`、相关 `tools/test-*.ps1`。

## 5. 验收命令

```powershell
pwsh -NoProfile -File tools/test-ui-presets.ps1
pwsh -NoProfile -File tools/test-canvas-bindings.ps1
pwsh -NoProfile -File tools/test-canvas-preview.ps1
pwsh -NoProfile -File tools/test-canvas-gpu.ps1
pwsh -NoProfile -File tools/test-font-ui.ps1
pwsh -NoProfile -File tools/test-font-cook.ps1
```

- 合批/绘制验收看实测像素与回读（`docs/canvas-testing.md`、`docs/ui-validation.md`），不要只断言对象数量。
- 1920×1080 原生/Full HD 离屏回读是常见验收尺寸；写明实际平台与后端。

## 6. 红线

- 业务状态不由 UI 私自写入；UI 只读快照并派发命令（MVC 边界）。
- 不在每帧重建全部控件或文本图集；脏标记驱动更新。
- 不假设所有宿主都能渲染 WebGPU 或任意后端；按平台能力与 `blackengine-platform-export` 选路。
- 未在目标窗口/实机看到之前，不把“坐标计算正确”当作视觉验收通过。
