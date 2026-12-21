# 手牌取景与采样对照

先看 `build/card-lighting/Comparison.png`。同一行四张牌的插图、字号、灯光和布局相同。左列用 58° 倾角和 660 焦距，右列用 8° 和 1100。角度是卡台倾角。上排用最近邻，下排用分级纹理和 4×4 子像素采样。另一个文件 `Sampling.png` 将右列第三张牌的同一块区域按整数倍放大，便于看描边和字形。

在 BlackEngine 根目录运行以下命令。

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
Invoke-BeProcess $w @('build-bin','examples/card-lighting/Compare.wang','--backend','native','--no-plugins','-o','build/card-lighting') 180
$name = if ($IsWindows) { 'blackengine.exe' } else { 'blackengine' }
Invoke-BeProcess (Resolve-Path (Join-Path 'build/card-lighting' $name)).Path @() 120
```

macOS 实测远景每张牌约 5800 像素，近景约 30000。近景保留了更多卡名和面部细节。下排在斜边和文字笔画上的锯齿更少。示例同时改变焦距和倾角，也同时启用了 mip 和超采样，不能单独归因到其中一个参数。帧哈希为 `-654966885976637`，局部有 25220 个不同像素。不同像素数不代表画质评分。

对照使用引擎的 Image、SpriteMips、Text、Png，透视投影与超采样由示例实现。这里没有经过 GPU 或完整的 3D 渲染管线。[CardBattle 的手牌回放](https://github.com/neko233-com/BlackEngine-template-CardBattle/blob/76c30cd/Hand.md) 则可对照插画与程序化卡面。两者共享本次生成的原创四格图集，运行时不需要下载。

## 维护图集

仓库已带可直接读取的 `starfall.png`。仅在替换时，才把可信的 1254×1254 非隔行 RGB8 或 RGBA8 PNG 放在 `build/card-lighting/original.png`，按以上方式编译并执行 `Normalize.wang`。导入会写入新的 `examples/card-lighting/starfall.png`，先校验块长度和 CRC，再逐字节验证编码往返。透明色块或动画会被拒绝。回归命令如下。

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
Invoke-BeProcess $w @('test','examples/card-lighting/Normalize.test.wang','--strict') 90
Invoke-BeProcess $w @('test','examples/card-lighting/Normalize.test.wang','--strict','--native') 90
```
