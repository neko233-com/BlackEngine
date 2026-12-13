# Gameplay 键盘映射

在 **Project Settings → Keyboard** 选键位、调整动作，保存后重新 Play 或构建。只改项目根目录的 `keyboard.settings.json`；没有文件时沿用模板。编辑器的 Scene 快捷键、手柄、屏幕触控按钮不随之改变。

```json
{"format":"be.keyboard/1","KeyA":0,"KeyJ":1,"KeyK":18}
```

上例禁用 A，用 J 左移，K 同时触发向右和第一个动作。移动是 1 左、2 右、4 前/上、8 后/下，动作是 16、32、64。绑定多个动作时将值按位或。2D 的动作分别是三个升级选项，3D 分别是左右环绕和拾取。R 保留为重启（128），不是可配置键。

| 键位 | 默认 |
|---|---|
| KeyA、KeyD、KeyW、KeyS 和 ArrowLeft、ArrowRight、ArrowUp、ArrowDown | 1、2、4、8 |
| KeyQ、KeyE、Space | 3D 16、32、64 |
| Digit1、Digit2、Digit3 及 Numpad1、Numpad2、Numpad3 | 2D 16、32、64 |
| 其余字母和数字 | 0（未分配 gameplay 动作） |

按键表的固定顺序是 KeyA 至 KeyZ（跳过 KeyR），Digit0 至 Digit9，Numpad0 至 Numpad9，四个方向（左、右、上、下），Space。运行 `pwsh -NoProfile -File tools/keyboard-map.ps1 -Names` 可列出全部字段。文件限 4096 字节，UTF-8，可带 BOM；禁止链接、重复或未知字段、大小写变体、小数、负数和超出 0–127 的值。省略字段和显式 0 不等价。

## 运行规则

- 同一动作有多个按键时，松开一个不会取消其余键。短按保留到下一次有逻辑步的采样；R 和 2D 升级只在动作从未按下到按下时触发一次，多步追帧不重复。方向和 3D 动作持续按住有效。失焦清除键盘输入。
- Windows 用 VK，Android 外接键盘用 KeyEvent，浏览器用 KeyboardEvent.code。非美式布局和 NumLock 的操作系统转换可能不同。Windows 仍保留编辑器播放快捷键和 3D 未映射数字 2 的独立场景音效。
- Windows、Android APK/AAB 和浏览器 WebGPU 的 gameplay 玩家在构建时接入。iOS 和小游戏暂不支持该键盘表。没有为这些输入增加 Wang 每帧调用或设备 ABI。Windows/Web 的代码热更检查有效表是否改变，有变化时需重建；Android 双工程比较要求两端映射相同。

## 复验（在引擎根目录，PowerShell 7）

```powershell
pwsh -NoProfile -File tools/test-keyboard-map.ps1
pwsh -NoProfile -File tools/test-gamepad-map.ps1 -Projects
pwsh -NoProfile -File tools/windows/test-keyboard.ps1 -Binding default
pwsh -NoProfile -File tools/windows/test-keyboard.ps1 -Binding custom -GraphicsBackend d3d12 -Package
pwsh -NoProfile -File tools/windows/test-keyboard.ps1 -Template demo3d -Binding custom -Direct
pwsh -NoProfile -File web/test-keyboard.ps1 -Reload
pwsh -NoProfile -File tools/android/test-gamepad.ps1
pwsh -NoProfile -File tools/android/verify-mumu-gamepad.ps1 -Profile demo2d -Custom -Keyboard
pwsh -NoProfile -File tools/android/verify-mumu-gamepad.ps1 -Profile demo3d -Keyboard
```

Web 需要 Edge 硬件 WebGPU、编译工具链和 playwright-core。MuMu 脚本只针对本机指定实例和全新临时应用 ID，完成后卸载本次应用；输入来自 ADB，不是实体键盘或手柄。去掉 -Keyboard 可测默认表。
