# Windows：从输入到 GPU 的 3D 回放

用新建的 demo3d gameplay 工程、烘焙的 main.scene、Wang AOT 和真实 Windows 图形设备回放。每个分片启动一个隐藏的 Matrix.exe；它不安装、不注入系统键盘、不读取玩家存档。只有测试构建包含这个驱动程序，正常游戏与 Live 不接收矩阵参数。

## 使用

在 BlackEngine 仓库根目录运行。依赖及硬件要求见 [Windows 图形后端](windows-graphics.md)。先用一个短分片定位问题：

```powershell
pwsh -NoProfile -File tools/windows/test-replay-matrix.ps1 -GraphicsBackend d3d12 -Start 0 -Count 128
```

完整回归（建议分别跑，避免互相影响）。每条命令输出一个新的 evidence 目录。用实际路径替换下文的 DX_DIR 和 GL_DIR。

```powershell
pwsh -NoProfile -File tools/windows/test-replay-matrix.ps1 -GraphicsBackend d3d12
pwsh -NoProfile -File tools/windows/test-replay-matrix.ps1 -GraphicsBackend wgl
pwsh -NoProfile -File tools/windows/check-replay-matrix.ps1 -Path DX_DIR/frames.bin -NegativeTests
pwsh -NoProfile -File tools/windows/compare-replay-matrix.ps1 -D3D12 DX_DIR -Wgl GL_DIR
```

- [录制脚本](../tools/windows/test-replay-matrix.ps1)默认检查完整周期。分片范围为左闭右开，检查已有分片时同样指定 Start 和 Count。只录制时加 `-CaptureOnly`，只产生 capture.json，不能算通过。完整验证通过才产生 report.json。
- 例号 i 从 0 开始。键为 `(40503 × i + 233) mod 131072`；奇数乘数在此周期上不重复。直接设 `-Start i -Count 1` 可定位一条输入。若仅连跑失败，保留此前的序列一起重现。
- [原生驱动](../tools/windows/emit-replay-matrix.ps1)通过玩家 HWND 发送 R 重置与三段按键变化。每段从 8 个方向和 1、4、7、8 个固定 tick 中选择。另选无动作、Q + 空格、E + 空格或仅空格，一共 32³ × 4 = **131072 组输入**。按正常 60 Hz 累计器驱动玩法，最后一次绘制回读 320×240。一个用例不是每个 tick 都读图。
- frames.bin 是每条 96 字节的小端记录：uint32 键、相位，20 个 float32 姿态值，uint32 RGB 签名、与首像素颜色不同的像素数。全量为 12 MiB，不保存 13 万张图。签名是按 RGB 整数逐像素异或再乘 FNV 质数的 32 位摘要，不防碰撞。
- [独立校验](../tools/windows/check-replay-matrix.ps1)用整数厘米、按步计算的距离和解析公式验证位移、镜头、拾取、闪光、目标和相位；同一相位及原始浮点姿态重复出现时，单后端签名和覆盖数都应一致。完整运行还拒绝恒定画面。负例仅修改内存副本。
- [跨后端比对](../tools/windows/compare-replay-matrix.ps1)只接受同一编译器、模板版本和分片的通过报告，并校验二进制 SHA-256。要求键、相位和姿态逐位相同；覆盖数差不得超过总像素的 0.1%。覆盖数相同不代表颜色或位置相同，RGB 签名一致率单列，不以它判定画质。要核对逐像素误差，另外对正常包运行 [compare-renderers.ps1](../tools/windows/compare-renderers.ps1)。

## 验收范围

这是单模板、单相机、固定速度的参数化回放。方向序列可能收敛到相同姿态；两后端跑同一序列不能把用例数翻倍。不同于 [CPU 编解码矩阵](scene-matrix.md)，也不能替代真实输入设备、安装、联网、热更、移动平台或人工画面验收。
