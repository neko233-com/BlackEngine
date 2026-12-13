# Windows WGL 玩家截图

针对 `PrintWindow(hwnd, dc, 3)` 成功但只返回白色的情况，WGL 平台宿主按请求读取本窗口已交换的 `GL_FRONT`，按自下而上的 BGRA 交给 GDI。不会截取桌面、重演输入或合成截图。编辑器自身的 WGL 面板不是这个处理器的目标；验证看两个原生游戏子窗和它们在父窗中的对应区域。

窗口子类在上下文就绪后挂接，销毁时移除。除有效的 `WM_PRINTCLIENT` 外，实测系统还会以同步 `WM_PAINT` 和嵌入子窗整区失效请求重绘。后者使用 `BeginPaint` 返回的重定向 DC，不把调用进程的 HDC 当作本进程对象。渲染循环不主动请求重绘或逐帧回读。每个实例首次成功会记录一次 `event=wgl-print`，值为客户区宽度。

窗口隐藏、最小化、尚未呈现、尺寸正在变化、上下文或目标 DC 不可用时不输出图像。单边至多 8192 像素，总计至多 16,777,216 像素。这个限制只针对打印路径，不改变玩家渲染分辨率。

在同级 BlackEngine-Editor 运行以下命令，使用临时项目和独立玩家目录，无需安装：

```powershell
pwsh -NoProfile -File verify-duo.ps1
pwsh -NoProfile -File verify-duo.ps1 -Sprites
```

查看每次生成的 `build/pair-*/pixels.json`、`session.log` 及独立的 `profiles/`。窗口可见或日志成功并不能代替像素验收；不同驱动或窗口重定向策略仍可能不支持此路径。

2026-12-13，Windows x64 / RTX 5070 Ti：2D、3D 各两个 436×396 玩家窗口通过原像素门禁，包括返回 Game、仅 P1 移动和 P1 重开。2D、3D 的 P1 移动后分别有 11,556 和 408 个采样点改变（各 19,140 个）。同一批 EXE 用 `pwsh -NoProfile -File tools/windows/test-present.ps1 -GraphicsBackend wgl -Exe <Game.exe>` 复验，横屏、竖屏、最小化后恢复及最终尺寸全部取得非纯色图。
