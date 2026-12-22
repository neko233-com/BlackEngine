# 引擎离屏分辨率

引擎软件入口 `src/main.wang` 在没有指定分辨率和比例时，按 `RenderDensity.DefaultPercent()` 的 200% 渲染 HD 画布，实际输出为 2560×1440。每个方向各放大两倍，像素数是 HD 的四倍。`--plan` 仅检查并输出计划，不分配图像或创建目录。`bench` 和 `shots` 仍使用 320×180 和 640×360 回归尺寸，不接受分辨率参数。其他 Player、窗口、移动端和编辑器由各自入口管理。

## 在仓库根目录检查计划

使用 PowerShell 7 和本机 Wang 编译器，复用内容寻址增量缓存。

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
$base = 'build/hd-display-check'
$hub = Invoke-BeBuildBin -Wang $w -Entry src/main.wang -OutDir "$base/hub" -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 140
$exe = $hub.Exe.FullName
Invoke-BeProcess $exe @('--plan') 20
Invoke-BeProcess $exe @('--post','--plan') 20
Invoke-BeProcess $exe @('--post','--portrait','--plan') 20
Invoke-BeProcess $exe @('--scale','100','--plan') 20
Invoke-BeProcess $exe @('--resolution','hd','--plan') 20
Invoke-BeProcess $exe @('--resolution','4k','--plan') 20
Invoke-BeProcess $exe @('--scale','50','--resolution','4k','--plan') 20
Invoke-BeProcess $exe @('--resolution','pixel','--width','320','--height','180','--plan') 20
Invoke-BeProcess $exe @('--resolution','fhd','--scale','150','--plan') 20
```

## 参数

| 参数 | 规则 |
| --- | --- |
| `--resolution` | 显式选择预设时默认按 100% 输出。支持 `hd` 1280×720、`fhd` 1920×1080、`qhd` 2560×1440、`uhd` 或 `4k` 3840×2160、`8k` 7680×4320。名称不区分大小写 |
| `--resolution pixel` | 默认 320×180。可同时给出正整数 `--width` 和 `--height`，控制绘制画布，不做颜色量化或画风转换 |
| `--scale` | 指定 1–1600 的整数百分比，两轴分别四舍五入。省略预设时相对于 HD 计算。参数顺序不影响结果。pixel 只接受 100 的整数倍 |
| `--portrait` | 横向画布转为长边朝上，竖向和正方形保持原样。相机按最终纵横比投影 |
| `--post` | 整帧 Bloom、色调映射和暗角，最多 3,686,400 像素。默认 2× HD 可以启用后处理，4K 后处理请求会在写文件前明确拒绝 |
| `--plan` | 报告模式、宽高、缩放、像素数、分段行数、图像数据预算和预计 PNG 字节数 |

## 预算和画质

`DisplayProfile.Resolve` 限制每边 1–7680 和总像素 ≤33,177,600。默认每段复用至多 128 行的软件颜色与深度缓冲。投影和裁剪采用全幅高度，光空间阴影不随段偏移。开启后处理时保留整幅图像和 Bloom 蒙版，避免分段接缝。`Post.BoxBlur` 在每行和每列使用滑动求和，完成一整条线后写回。横向、纵向各自截断至整数，边缘仅统计有效样本。临时图像只需长边长度的一行。

`buffer_bytes` 计入紧凑 RGBA、Wang 标准库 PNG 输出和软件图像有效载荷。软件图像每像素三个 int64 通道和一个 float64 深度，共 32 字节。后处理的软件图像字节数为 `32 × (2 × 宽 × 高 + max(宽, 高))`。总上限仍为 320 MiB。此数不含运行时对象、列表预留、阴影、网格或文件系统开销，不能当作进程峰值。

| macOS 原生计划 | 渲染尺寸 | 图像数据预算（字节） | PNG 字节 |
| --- | --- | ---: | ---: |
| 默认 | 2560×1440 | 39,996,468 | 14,765,108 |
| 默认 + 后处理 | 2560×1440 | 265,522,228 | 14,765,108 |
| 默认 + 竖屏后处理 | 1440×2560 | 265,523,348 | 14,766,228 |
| 显式 HD | 1280×720 | 12,620,968 | 3,691,688 |
| 显式 4K | 3840×2160 | 82,126,568 | 33,220,328 |

## 增量验证

```powershell
pwsh -NoProfile -File ./tools/be.ps1 test DisplayProfile Post:Bloom
pwsh -NoProfile -File ./tools/be.ps1 test Post:FullStack
$proof = Invoke-BeBuildBin -Wang $w -Entry tests/DisplayProfile.test.wang -OutDir "$base/verify" -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 120
Invoke-BeProcess $proof.Exe.FullName @('--blur-probe') 60
```

发布快照在 macOS 上运行上述九项计划检查，VM 和 native 各通过八项增量测试，包括小尺寸非方形图像、单列和单行的逐通道整型模糊对照。原生模糊探针以 640×360 图像、半径 3 连续执行八次，改动前后摘要均为 525173753。三次进程墙钟分别为 994、685、701 ms 和 815、512、503 ms，包含 guard 启动、输入初始化与摘要计算。仅作本机对照。`DisplayProfile` 模块严格所有权检查通过，发布快照的整个主入口依赖图仍有 145 处诊断。默认 2× 的实际 PNG、Windows、Linux 和 GPU 未验证。

## 按需复验历史 HD 和 4K 截图

仅在相关无窗口检查通过且需要复验画面时运行。每次会在指定目录创建或覆盖 `main.png`。历史参考图须显式选择 HD，避免生成新的默认尺寸。校验程序比对 PNG 大小、宽高、CRC、解码结果和非背景像素，并逐像素比较带阴影的 HD 整帧与分段渲染。

```powershell
Invoke-BeProcess $exe @('--mode','demo','--resolution','hd','--out',"$base/hd") 100
Invoke-BeProcess $exe @('--mode','demo','--resolution','4k','--out',"$base/4k") 200
Invoke-BeProcess $proof.Exe.FullName @() 180
```
