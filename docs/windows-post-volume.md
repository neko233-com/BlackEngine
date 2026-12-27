# Windows 游戏画面的后处理

在 BlackEngine Editor 的 Project Settings → Post Processing 调整数值，保存后启动新的 Play 或构建 Windows 包。也可以在工程中直接编辑 `assets/post.json`。Windows 2D 与 3D gameplay Player 的后处理只使用 D3D12。[浏览器和小游戏的 WebGPU 玩家](webgpu-web-validation.md#工程后处理)和[移动端](mobile-post-volume.md)使用相同参数。

```json
{
  "format": "be.post/1",
  "enabled": true,
  "brightness": 12,
  "contrast": 300,
  "saturation": 208,
  "vignette_strength": 112,
  "vignette_radius": 120,
  "bloom_threshold": 164,
  "bloom_strength": 96,
  "tonemap": true
}
```

以上是 Cinema 预设。普通构建只在启用配置时创建后处理资源。启用 BEPRES1 演出频道的构建始终保留动态处理通道，首次收到有效候选前使用随包配置。接收凭证写入成功后，调色、镜头、字幕和淡出一起切换。所有字段必填，数值必须是十进制整数。配置为单个普通 ASCII 文件，1–4096 字节，无 BOM、转义、链接、重复或未知字段。禁用时同样校验。Windows 构建在原生编译结束后核对配置摘要。详见[签名演出资源](project-signed-updates.md#演出资源频道)。

| 字段 | 范围 | 默认 |
|---|---|---|
| enabled / tonemap | 布尔 | false |
| brightness | −128…128 | 0 |
| contrast | 0…512 | 256 |
| saturation | 0…256 | 256 |
| vignette_strength | 0…256 | 0 |
| vignette_radius | 0…256 | 256 |
| bloom_threshold | 0…255 | 190 |
| bloom_strength | 0…256 | 0 |

## 画面与成本

D3D12 在直接队列上将场景渲染到 BGRA8，再转为着色器输入。GPU 用一个全屏三角形写回调色结果。大小变化时重建中间表面。额外颜色表面约每像素 4 字节。

着色器共享同一段公式。取 8 位 RGB，亮度权重为 (54,183,19)/256。超过阈值的高光经 5×5 帐篷核扩散（两轴权重均为 1,2,3,2,1，边缘钳制），按强度叠加。关闭辉光时编译掉邻域采样。然后依次执行可选 Reinhard 映射、以 128 为中心的对比度、亮度偏移、饱和度、径向暗角。暗角半径相对于半条对角线。Alpha 透传。这是 LDR 效果，不是 HDR 光照；GPU 浮点计算、像素中心和边界处理与[软件体积](post-volume.md)的整数路径不做逐字节等价承诺。

在 Performance Debugger 中点 Replay，对照主批或粒子、Post FX 和 Present。GPU 时间含后处理，不是单独的滤镜耗时。若对比度设为 0 等极端设置使画面成为纯色，参考游戏的移动和换图可见性门禁可能拒绝打包；请在调色时保留可辨识的游戏内容。

## 复验

```powershell
pwsh -NoProfile -File tools/test-post-settings.ps1
pwsh -NoProfile -File tools/windows/test-post-volume.ps1 -GraphicsBackend d3d12
pwsh -NoProfile -File tools/windows/test-presentation-render.ps1
```

D3D12 验证分别在 2D 和 3D 项目生成缺省、启用、关闭三种 EXE 和 MSI，并读取 EXE 的 GPU 图像。比较关闭与缺省的哈希，检查输入轨迹相同，并对启用版起始和移动帧逐像素核对独立数值参考。演出测试另行对照动态镜头、亮度、字幕及无效签名拒绝路径。
