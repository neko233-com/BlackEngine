# 引擎离屏分辨率

引擎主程序 `src/main.wang` 的 demo 默认以 HD 渲染。可在不分配图像、不创建目录的情况下用 `--plan` 检查输出。修改只作用于这个软件渲染入口。独立游戏的 Player、窗口、移动端和编辑器保持各自设置。`bench` 和 `shots` 仍使用轻量回归尺寸，不接受分辨率参数。

## 在仓库根目录复现

使用 PowerShell 7。以下命令构建专用验证二进制，不替换现有运行实例。每次写图会在给定目录创建或覆盖 `main.png`。

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
$name = 'blackengine'
if ($IsWindows) { $name += '.exe' }
$base = 'build/hd-display-check'
Invoke-BeProcess $w @('build-bin','src/main.wang','--backend','native','--no-plugins','-o',$base) 140
$exe = Join-Path $PWD $base $name
Invoke-BeProcess $exe @('--plan') 20
Invoke-BeProcess $exe @('--mode','demo','--resolution','4k','--plan') 20
Invoke-BeProcess $exe @('--mode','demo','--out',"$base/hd") 100
Invoke-BeProcess $exe @('--mode','demo','--resolution','4k','--out',"$base/4k") 200
Invoke-BeProcess $exe @('--mode','demo','--post','--out',"$base/hd-post") 90
```

## 参数

| 参数 | 规则 |
| --- | --- |
| `--resolution` | `hd` 1280×720，`fhd` 1920×1080，`qhd` 2560×1440，`uhd` 或 `4k` 3840×2160，`8k` 7680×4320。名称不区分大小写 |
| `--resolution pixel` | 默认 320×180。可同时给出 `--width` 和 `--height`。尺寸必须是正整数。这里控制实际绘制画布，不做颜色量化或画风转换 |
| `--scale` | 1–1600 的整数百分比，默认 100。两轴分别四舍五入。pixel 只接受 100 的整数倍 |
| `--portrait` | 横向画布转为长边朝上，竖向和正方形保持原样。相机按最终纵横比投影 |
| `--post` | 整帧 Bloom、色调映射和暗角，最多 2,073,600 像素。4K 请求会在写文件前明确拒绝 |
| `--plan` | 只解析和报告模式、宽高、缩放、像素、分段行数、图像数据预算和预计 PNG 字节数 |

## 预算和画质

`DisplayProfile.Resolve` 先限制每边 1–7680 和总像素 ≤33,177,600，再计算缓冲区。默认每段复用至多 128 行软件颜色与深度缓冲。投影和裁剪始终采用全幅高度，光空间阴影不随段偏移。每段会重算阴影。开启后处理时保留全幅，避免跨段模糊与暗角接缝。

`buffer_bytes` 按紧凑 RGBA、Wang 标准库 PNG 输出和软件图像有效载荷相加。软件图像每像素三个 int64 通道和一个 float64 深度，共 32 字节。后处理包含三张全幅图。总上限 320 MiB。此数不含运行时对象、列表预留、阴影、网格或文件系统开销，不能当作实测进程峰值。PNG 使用 RGBA8 和 stored DEFLATE，按字节缓冲直接写文件。写入中断时应重新生成。

## 验证

```powershell
pwsh -NoProfile -File ./tools/be.ps1 test DisplayProfile
Invoke-BeProcess $w @('build-bin','tests/DisplayProfile.test.wang','--backend','native','--no-plugins','-o',"$base/verify") 120
Invoke-BeProcess (Join-Path $PWD $base 'verify' $name) @() 180
```

快速测试不依赖本地图像。专项 AOT 验证入口使用上方两张原生截图，验证文件大小、PNG 宽高、CRC、解码、透明度和非背景像素。另用一个投射阴影的场景逐像素比较 HD 整帧及分段渲染。

| macOS AOT | 图像数据预算（字节） | PNG 字节 | 解码后非背景像素 |
| --- | ---: | ---: | ---: |
| HD | 12,620,968 | 3,691,688 | 494,945 |
| 4K | 82,126,568 | 33,220,328 | 4,453,486 |

VM 和 native 各通过 4 个策略及边界用例。HD 两次全幅对照分别设置近裁剪面 0.1 和 4.6，每次检查 921,600 像素，RGB 差异均为 0，深度差超过 1e-12 的像素均为 0。另实跑 HD 后处理，确认 4K 后处理拒绝且未建输出目录。其他分辨率、Windows、Linux、GPU 与真机未验证。独立策略模块严格所有权检查通过，引擎主入口依赖图仍有 149 处所有权诊断。
