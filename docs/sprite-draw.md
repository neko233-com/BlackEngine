# 软件 UI：九宫格精灵

`src/ui/sprite_draw.wang` 直接把 `src/ui/slice.wang` 的九宫格几何绘制到 `image.Image`。目标为 RGB8 软件帧缓冲；只混合颜色，不修改深度。设置可由编辑器导出的 `be.sprite/1` 旁车读取，图片 RGB 和可选透明度来自调用方。

## 用法

```wang
import "../src/ui/sprite_draw.wang" as sprite;
import "../src/ui/slice.wang" as slice;
import "../src/core/image.wang" as image;
@version("1")

fn panel(dst: image.Image, source: image.Image, sprite_json: string, opacity8: List<int64>) {
    let options = slice.decode(sprite_json);
    Assert(slice.valid(options, source.w, source.h));
    // RGB 图直接绘制
    sprite.draw(dst, source, options, 10, 20, 320, 128);
    // 透明度、相交裁剪和末端不足一格的平铺
    options.tiled = true;
    let bounds = sprite.clip(0, 0, dst.w, dst.h);
    sprite.draw_masked(dst, source, options, -12, 170, 320, 128, opacity8, 192, bounds);
}
```

- 坐标以目标左上角为原点，X 向右、Y 向下，矩形采用 x、y、宽、高，右下边不含。位置允许负数，目标宽高 1..32768。像素绘制不隐式应用 pivot 或 ppu；若按世界单位使用，由宿主先换算目标矩形。
- `settings.left/top/right/bottom` 以源图像像素计量。四角尺寸保留；目标过小时对边按比例缩小。`fill=false` 留空中心。`tiled=false` 拉伸；true 为重复边和中心，最后一格裁短。先生成完整九宫格，再做目标和 Clip 相交，因此裁剪不会重置平铺或采样相位。
- `settings.point=true` 最近邻；false 在目标像素中心使用 Q8 双线性过滤。采样边界限制到每个源切片内部，过滤权重先乘以源透明度，避免透明纹素的隐藏颜色污染边缘。不做线性光色彩管理或缩小时的多级纹理过滤。
- 使用独立、不相互别名的源和目标图。遮罩为未预乘源 RGB 配套的行优先单通道列表，长度 `source.w*source.h`，每个值夹紧到 0..255；空列表表示完全不透明。整体 opacity 亦为 0..255。返回实际参与混合的像素个数；形状、设置、裁剪或参数非法返回 −1；全透明、完全被裁剪、空几何或超过 4096 个切片的防护上限返回 0。
- API 不加载或解码 PNG，不自动将旁车注入 Player，也不代表 GPU 提交。GPU 宿主可直接消费相同的 `slice.regions`；此实现用于软件 UI、预览和帧对照。

## 本机验证

```powershell
$w = (Get-Item ../wang/target/release/wang.exe).FullName
foreach ($test in 'slice','sprite_draw') {
    & $w test "tests/$test.test.wang" -j 1 -v
    & $w test "tests/$test.test.wang" -j 1 -v --native
}
$demo = (Get-Item tests/sprite_draw_demo.wang).FullName
$out = [IO.Directory]::CreateDirectory("$PWD/build/sprite-proof-$([guid]::NewGuid().ToString('N'))").FullName
pwsh -STA -NoProfile -File tools/cook-font.ps1 -Corpus $demo -OutDir "$out/font" -Size 19
Push-Location -LiteralPath $out
try {
    & $w build-bin $demo --backend native --no-plugins -o bin
    if ($LASTEXITCODE) { throw 'AOT build failed' }
    & ./bin/blackengine.exe
    if ($LASTEXITCODE) { throw 'Frame render failed' }
} finally { Pop-Location }
```

Windows x64 实测：几何 3 项、绘制 4 项，解释器与原生 AOT 各 7/7。四角与留空哈希 3695922953677797，平铺裁剪 7946015728959998，透明混合 8123447794917605。实际 800×336 软件图像含中文、英文和三种九宫格样式，证据 `build/sprite-proof-62aa8a2736454902ba2046198ce19bf8/sprite-draw.png`。
