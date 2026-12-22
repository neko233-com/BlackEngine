# 工作区、背板与渲染倍率

2026-12-23，Apple M4。通过 [DisplaySurface](../../../src/graphics/DisplaySurface.wang) 查询 NSScreen，逻辑屏幕 1920×1080，可用桌面 1920×985，标题栏 32。两个场景默认居中内容 1632×918，含标题高 950，未强制放大到 Full HD 逻辑窗口。

- 显示工作区、非法句柄、逻辑坐标、HUD 命中、三档密度、渲染目标、主程序与独立性能场景均已做增量无窗口检查和所有权构建。
- 在系统报告 2× 时，NSView 背板和实际四角非黑的读回为 3264×1836。独立性能场景同尺寸保存 100 人远景 PNG，CRC 3646588953。CGL 的独立 backing size 查询返回 0×0，不能用它确认尺寸。
- 后一次系统报告 1×，同一窗口背板 1632×918。通过主场景 HUD 依次选择 1×、3×、2×，三维目标分别为 1632×918、4896×2754、3264×1836，输出保持 1632×918。切回 2× 后 CRC 不变，场景时钟和天空盒构建次数未变。没有更改系统显示设置。
- 从仓根运行 `pwsh -NoProfile -File ../BlackEngine-template-AnimGirl/run.ps1 -Mode display -Language zh-CN`，随后 `pwsh -NoProfile -File ../BlackEngine-template-AnimGirl/run.ps1 -Mode display-readback`。主场景使用缩放后的物理像素绘制 HUD 和气泡，三维渲染倍率独立。同一会话跨显示器拖动、Windows、Linux 和显示器最终扫描输出未验证。
