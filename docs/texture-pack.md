# 从单张 PNG 生成 GPU 压缩纹理

在仓库根目录运行。输入是完全不透明的 PNG，输出是单张二维 KTX 1.0 文件。把格式名换成 `etc2` 或 `bc7` 即可切换编码器。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 cui texture INPUT.png astc OUTPUT.ktx
```

| 选项 | 块格式 | 每块 | 目标侧需要支持 |
| --- | --- | --- | --- |
| astc | ASTC 4×4 LDR | 16 B | GL_COMPRESSED_RGBA_ASTC_4x4_KHR |
| etc2 | ETC2 RGB8 | 8 B | GL_COMPRESSED_RGB8_ETC2 |
| bc7 | BC7 模式 6 | 16 B | GL_COMPRESSED_RGBA_BPTC_UNORM |

## 导入约定

- 按 [KTX 1.0 规范](https://registry.khronos.org/KTX/specs/1.0/ktxspec.v1.html) 写入小端头。方向元数据为 `KTXorientation=S=r,T=d`，第一行在上。第一个 imageSize 位于偏移 92，每级像素数据紧随该级长度字段。
- 每级宽高各自减半、向下取整，最小为 1。使用前一级未压缩数据按覆盖面积加权，奇数尺寸保留边缘像素的贡献。末级为 1×1。只在编码 4×4 边界块时复制最外侧像素。源图尺寸不必为 4 的倍数。
- 通道按线性 UNORM 数值处理。当前没有 sRGB 线性化、法线重归一化、图集防串色或透明度覆盖率保持。任一像素 alpha 小于 255 都会拒绝整图。图集应先准备足够的边距。
- Wang 入口 `src/assets/texture_pack.wang` 提供 `pack_rgba` 和 `pack_bgra`，均接受从左上开始、无行填充的 8 位四通道字节和宽、高、格式。失败返回 `ok=false`、原因、0 级与空缓冲。单轴尺寸范围为 1 至 8192。8192×8192 时原始输入约 256 MiB，ASTC 或 BC7 文件约 85 MiB，首个缩小层 64 MiB。另需解码、运行时及编码器临时内存，尺寸上限不代表吞吐量保证。
- 输出包含完整纹理 mip 链。选用哪一级由运行时采样器决定。模型简化、玩家资源包自动接入与设备实机上传仍需单独验证。

## 增量回归

```powershell
pwsh -NoProfile -File ./tools/be.ps1 test texture_pack texture_etc2:encoder_roundtrip
```

回归读取头、方向、级别和块数据，覆盖单像素、非整尺寸、通道顺序、越界尺寸、异常长度、透明输入及 ETC2 行列方向。
