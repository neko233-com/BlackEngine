# 角色导入内存与 HD 读回

## 本机对照

2026-12-22，macOS arm64 / Apple M4，兄弟仓 Wang 1.0.0 Release，SHA-256 前缀 `DDB5D058041C`。同一份本地 PMX，116,537 个源顶点，167,896 个三角形，219 个关节，49 种材质，10 张命名 PNG，共 76,685,824 像素。原始资源和暂存副本均不进入库。未提供 VMD，使用程序待机。

两次独立进程运行 `--check model.pmx`，外层 `/usr/bin/time -l` 读取 maximum resident set size，计入进程启动、模型读取、骨架、网格、姿势和贴图解码。编译、复制、窗口和 GPU 不在这个测量内。表中单位为 MiB。

| 实现 | 峰值 RSS | 进程总耗时（秒） |
| --- | --- | --- |
| 保留各张 RGBA 图 | 605.69、618.67 | 7.40、6.67 |
| 顺序读，不复用存储 | 618.94 | 6.26 |
| 顺序读，复用解码缓冲，RGB 在原地扩展 | 186.38、184.34 | 6.36、5.98 |

单纯缩短引用寿命未降低峰值。现在 RGB 扫描行放在 RGBA 平面末端，每行消耗 `width-1` 字节的预留区。RGBA 的滤镜字节使用独立短尾部，每次仅校验本图的有效范围。该角色共申请一次 67,108,864 字节的解码平面。独立像素接口仍可供编辑器使用。文件大小、读取次数和内存块数量各自计量，RSS 不能推导堆碎片率。这里只比较该模型的短样本。

## GPU 检查

macOS 原生离屏 GL 在 1920 × 1080 输出固定机位。优化前后的绑定姿势、转头全身和特写 PNG 的 SHA-256 分别逐一相同，帧 CRC 依次为 `576991894`、`2124342673`、`2963047982`。转头改变 85,548 像素，贴图开关改变 175,764 像素，边缘平滑改变 7,423 像素。共有 25 批绘制，缺失漫反射图为 0。

- 贴图共提交 306,743,296 字节，149 次传输。上传暂存一次申请 2,097,152 字节。网格提交 11,620,912 字节，50 次传输，共用 2,107,360 字节的暂存。
- 流式 `cpuImageBytesDetached` 为 0。CPU 准备阶段没有保留独立像素副本。`prepareGpuMs` 包含 PNG 解码，不能单独代表 GPU 耗时或与旧的纯上传阶段直接比较。
- 另一组上传对照用 4096²、2048²、1025 × 1081、31 × 19 四张图，88,320,536 字节，热身一次后测三次并在计时后检查每一行的首尾像素。四块临时缓冲改为一块，最大块 64 → 2 MiB。原路径、标量分段和 SIMD 分段的 CPU 提交中位数约 387、488、129 ms。数值来自独立图像样本，不能外推为游戏帧率。
- 故障探针在第一个槽已上传后损坏第二个槽，再单独降低像素预算。两个失败都撤销临时句柄，恢复 GL unpack 参数，纠正后两个槽的像素与独立解码一致。尚未测实体显存释放、长时碎片、Windows 和 Linux 原生图形路径。

## 增量复验

在仓根用实际有权访问的模型替换示例路径。先跑受影响的无窗口项，前置通过后才启用离屏和 HD。`-Offscreen` 要求宿主有离屏后端，缺失时直接报错。

```powershell
pwsh -NoProfile -File ./tools/test-skin-stream.ps1
pwsh -NoProfile -File ./tools/be.ps1 model check './Characters/Actor.pmx'
pwsh -NoProfile -File ./tools/test-skin-stream.ps1 -Offscreen
pwsh -NoProfile -File ./tools/be.ps1 model proof './Characters/Actor.pmx'
```

对应单元见 [Gzip](../packages/asset-library/tests/Gzip.test.wang)、[PNG](../tests/PngDecode.test.wang)、[贴图](../tests/SkinTextures.test.wang)、[蒙皮准备](../tests/SkinUpload.test.wang)、[分段](../packages/skinned-mesh/tests/TextureBands.test.wang) 和 [角色](../examples/ModelStudio/tests/Character.test.wang)。本次分别通过 7、11、6、7、2、1 条，VM 与 native 均执行，所有权检查开启。
