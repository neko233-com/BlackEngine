# 从单张 PNG 生成 GPU 压缩纹理

在仓库根目录用 pwsh 7.7 运行。输入是一张 PNG，输出为包含完整 mip 链的二维 KTX 1.0 文件。输出目录需要已存在，命令拒绝覆盖已有文件。选择格式时先确认目标设备能解码对应的块格式。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 cui texture INPUT.png astc OUTPUT.ktx
pwsh -NoProfile -File ./tools/be.ps1 cui texture INPUT.png bc1 CUTOUT.ktx
pwsh -NoProfile -File ./tools/be.ps1 cui texture INPUT.png etc2 MOBILE.ktx
```

| 选项 | 块格式 | 每块 | 目标侧需要支持 |
| --- | --- | --- | --- |
| astc | ASTC 4×4 LDR | 16 B | GL_COMPRESSED_RGBA_ASTC_4x4_KHR |
| bc1 | BC1，alpha 小于 128 为透明，否则为不透明 | 8 B | GL_COMPRESSED_RGBA_S3TC_DXT1_EXT（0x83F1） |
| etc2（全不透明） | ETC2 RGB8 | 8 B | GL_COMPRESSED_RGB8_ETC2（0x9274） |
| etc2（含透明度） | ETC2 RGBA8 EAC | 16 B | GL_COMPRESSED_RGBA8_ETC2_EAC（0x9278） |
| bc7 | BC7 模式 6（RGBA，支持 alpha） | 16 B | GL_COMPRESSED_RGBA_BPTC_UNORM |

## 导入约定

[脚本](../scripts/texture-pack.ps1) 为本次调用创建独立的输入快照。[Wang 入口](../src/tools/TexturePack.wang) 使用 [PngDecode](../src/core/PngDecode.wang) 处理非交错 RGB8 或 RGBA8，单边最多 4096 像素，文件上限 128 MiB。在 Windows 上超出这个子集的 PNG 沿用原有 System.Drawing 读取路径，单边上限 8192，每通道最多 8 位，实际格式取决于宿主解码器。Wang 解码失败时直接返回原因。导出端核对 KTX 头、各级长度和总文件大小，成功的单行 JSON 包括 `output`、`sha256`、`width`、`height`、`levels`、`bytes`。

- 按 [KTX 1.0 规范](https://registry.khronos.org/KTX/specs/1.0/ktxspec.v1.html) 写入小端头。方向元数据为 `KTXorientation=S=r,T=d`，第一行在上。第一个 imageSize 位于偏移 92，每级像素数据紧随该级长度字段。
- 每级宽高各自减半、向下取整，最小为 1。使用前一级未压缩数据按覆盖面积加权，奇数尺寸保留边缘像素的贡献。末级为 1×1。只在编码 4×4 边界块时复制最外侧像素。源图尺寸不必为 4 的倍数。
- 通道按线性 UNORM 数值处理。每级都按预乘 alpha 加权，BC1 随后应用透明阈值。连续透明度可选 BC7、ASTC 或 ETC2 EAC。当前没有 sRGB 线性化、法线重归一化、图集防串色或透明度覆盖率保持。图集应先准备足够的边距。
- [Wang 打包器](../src/assets/TexturePack.wang) 提供 `PackRgba` 和 `PackBgra`，均接受从左上开始、无行填充的 8 位四通道字节和宽、高、格式。失败返回 `ok=false`、原因、0 级与空缓冲。单轴尺寸范围为 1 至 8192。8192×8192 时原始输入约 256 MiB，ASTC 或 BC7 文件约 85 MiB，首个缩小层 64 MiB。另需解码、运行时及编码器临时内存。
- 输出包含完整纹理 mip 链。选用哪一级由运行时采样器决定。纯 Wang 网格简化入口在 `src/assets/MeshSimplify.wang`（顶点聚类，目标三角形预算、确定性输出、去退化三角形、法线/UV 平均，`tests/MeshSimplify.test.wang` VM/native 3/3）；设备侧实机质量预算与玩家资源包自动接入仍需目标设备验证。

## 增量回归

```powershell
pwsh -NoProfile -File ./scripts/test-texture-pack.ps1
```

macOS M4、Wang Release `889B1159` 下，[CLI 测试](../scripts/test-texture-pack.ps1) 用 2×1 PNG 覆盖上表五种布局，每种输出两级，验证 BC1 在 128 和 127 的分界、拒绝覆盖及 PNG CRC 错误。另用相同像素对照 VM 读取 PNG 与 native 读取 BGRA，BC1 两端均为 116 字节，ETC2 EAC 两端均为 132 字节，同一格式的文件 SHA-256 一致。[打包器测试](../tests/TexturePack.test.wang) 严格 VM 和 native 各通过 12 项。Windows 和 Linux 命令行、真实硬件解码与 GPU 采样未在本轮验证。各编码器细节见[纹理压缩](texture-compression.md)。
