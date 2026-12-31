# PCM16 波形预览

[Waveform.wang](../src/audio/Waveform.wang) 将单声道或交错双声道 PCM16 压缩为每个像素列的最小值和最大值，可以直接查询包络，也可以离线画到 [image.Image](../src/core/Image.wang)。模块只处理内存中的采样和画布，无需打开音频设备。WAVE 容器解析和 PNG 输出由 [WavePreview.wang](../src/tools/WavePreview.wang) 处理。

## 查看和试听文件

用 pwsh 7.7+ 在仓库根目录运行。第一条命令输出 HTML 和 JSON 路径。第二条按顺序采集整段及从 250 毫秒开始的 100 毫秒，逐行输出机器可读的结果。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 preview audio ./dialogue.wav
pwsh -NoProfile -File ./tools/be.ps1 cui audio ./dialogue.wav capture seek=250 span=100 capture
pwsh -NoProfile -File ./tools/test-wave-preview.ps1
```

支持 8 至 384 kHz 的单声道或双声道 PCM16 WAV，文件上限 32 MiB。起点和长度以整数毫秒给出，转换为采样帧时向下取整。长度为 0 表示一直到文件末尾。结束位置自动截到文件末尾，起点越界则报错。单次最多 48 张图、256 条指令、累计扫描 67108864 个声道样本。每张图显示该段的左右声道峰值，单声道仅提供 `peakLeft`。报告中的 `first` 和 `end` 构成左闭右开帧区间。

报告包含本地路径、源文件摘要、波形和峰值，分享前请检查。波形序列按抓取顺序浏览。点击“选择原音”并选中同一份 WAV，浏览器在本地核对文件摘要后才启用“试听选段”。切换选段、隐藏标签页或离开报告均停止试听。播放需要浏览器的 Web Audio 支持该采样率。报告不嵌入原始音频，也不请求麦克风权限。

安装了 playwright-core 和 Chromium 的环境可执行 `pwsh -NoProfile -File ./tools/test-wave-preview.ps1 -Browser`。可传 `-BrowserExecutable` 指定已安装的 Chromium。测试在静音模式核对实际提交播放的帧数、声道、采样率及样本。

## 从片段或混音结果绘制

下面的相对路径以 `src/tools/` 为基准。每次改变可见帧范围或像素宽度后，重新构建包络。只改变选区或播放头时直接重绘。

```wang
import "../audio/Waveform.wang" as wave;
import "../../packages/blackengine-audio-runtime/src/AudioSystem.wang" as audio;
import "../core/Image.wang" as image;
@Version("1")

fn preview(p:wave.Preview,img:image.Image,c:audio.AudioClip)->bool {
    const frames=c.pcm.Len() as int64;
    if (!wave.Clip(p,c,0,frames,img.w)) {return false;}
    if (!wave.SelectRange(p,frames/4,frames/2)) {return false;}
    return wave.Draw(p,img,0,0,img.h);
}
```

初始化时用 `wave.Create(960)` 和 `image.ImageNew(960,360)` 创建可复用对象。由持有预览对象的调用方更新 `p.cursor`。所有范围按**绝对采样帧**表示，左端包含，右端不包含。左右声道同时采样算一帧。若宿主用毫秒，可用整数运算 `timeMs*sampleRate/1000` 换算帧下标。

| 输入入口 | 源格式 |
|---|---|
| `Clip(p,c,first,endFrame,width)` | `audio.AudioClip.pcm` 单声道 |
| `Mix(p,system,first,endFrame,width)` | 最近一次有效混音的双声道小端字节，在下一次混音前读取。未混音或输出已清空时返回失败 |
| `Build(p,pcm,channels,first,endFrame,width)` | `List<int64>` 每项为一个有符号样本，取值为 −32768 至 32767 |
| `BuildBytes(p,bytes,channels,first,endFrame,width)` | `List<int64>` 每项为一个 0 至 255 的小端字节，双声道依次为左低、左高、右低、右高 |

上表各接口接收完整帧列表，只扫描可见范围内的样本。范围必须非空且完全落在源内。缩小时每一帧只参加一列的统计，尖峰和直流偏移都会保留。放大时保持当前样本直到下一帧，不做音频重采样。每列另外记录首尾样本，绘制时连接相邻列的真实边界。

## 长片段按块读取

1. 调用 `Begin(p,channels,first,endFrame,width)`，并将源定位到 `first`。再次调用 `Begin` 会放弃上次未完成的构建。
2. 按时间顺序反复调用 `Push(p,pcm)` 或 `PushBytes(p,bytes)`，只提交可见范围中的完整帧。每次返回后可以立即改写或清空输入块。若末块未填满缓冲区，须先将列表长度收缩到有效样本数。
3. 调用 `Finish(p)` 发布包络。缺帧时返回 `false`，可补齐后再次提交。半帧、超量输入或非法样本会终止构建，须重新开始。主动中止可调用 `Cancel(p)`。失败时检查 `p.error`，上一次完整包络仍可查询和绘制。

容量范围为 1 至 8192，非法容量返回 `capacity==0`。每次构建的宽度不能超过容量。绝对帧范围为 0 到 10¹²，最大值可用作结束边界。两组预分配缓冲区合计 `16*capacity` 个 `int64` 槽位，重建时交换读写缓冲区。该预算只涵盖包络数据，另需计入 Wang 列表开销、源文件、输入块及图像。单次构建工作量随可见帧数和显示宽度线性增长。大文件应在宿主分块读取并限制单次扫描量。请在同一线程串行操作同一预览对象。

## 查询、选区和画布

- `Low(p,column,channel)` 与 `High(p,column,channel)` 查询列的极值。下标从 0 开始，左声道为 0，右声道为 1，越界返回 0。
- `FrameAt(p,column)` 返回该列对应的首帧，`ColumnAt(p,frame)` 返回该帧覆盖的首列。超出当前视图时返回 −1。列号相对于绘制矩形左边缘。
- `SelectRange(p,start,endFrame)` 记录绝对帧选区，首尾相等时清除。选区只高亮与视图相交的列。设置 `p.cursor=-1` 隐藏播放头。平移、缩放和更换输入源都会保留这两个设置，切换素材时可主动清空。
- `Draw(p,img,x,y,h)` 使用已提交的 `p.width`，高度范围为 `8*channels` 至 65535。整个矩形必须位于画布内。绘制会保留圆角外的原像素和深度缓冲。双声道上轨为左声道，下轨为右声道。若需要覆盖旧面板的边角，请先填充宿主背景。

## 验证

在仓库根目录通过 PowerShell 7.7+ 运行 [Waveform.test.wang](../tests/Waveform.test.wang)。测试使用合成采样，检查非整除缩放、极值、左右声道、混音缓冲复用、分块边界、失败回滚、选区像素与重复绘制的图像摘要。

```powershell
#requires -Version 7.7
$ErrorActionPreference = 'Stop'
. ./scripts/guard.ps1
$wang = Get-Wang
Invoke-BeProcess $wang @('test','tests/Waveform.test.wang','--strict') 120
Invoke-BeProcess $wang @('test','tests/Waveform.test.wang','--strict','--native') 120
```
