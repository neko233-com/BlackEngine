# Windows 音频宿主

[winmm.wang](../src/audio/winmm.wang) 是 Windows x64 原生入口，可选接入 [Duplex 混音](audio-duplex.md)。输入为 48 kHz 单声道 PCM16，输出为 48 kHz 双声道 PCM16。通用业务模块即使启用音频也只提供软件混音，必须由宿主显式调用设备接口。

## 无声检查

从仓库根目录在 pwsh 7.7+ 执行。以下命令不录音、不播放、不请求设备句柄。

```powershell
$ErrorActionPreference = 'Stop'
. ./scripts/guard.ps1
$wang = Get-Wang
Invoke-BeProcess $wang @('test','tests/winmm_plan.test.wang','-j','1') 120
Invoke-BeProcess $wang @('test','tests/winmm_plan.test.wang','-j','1','--native') 300
$run = New-BeRunCache
try {
    $bin = Join-Path $run.FullName 'bin'
    Invoke-BeProcess $wang @('build-bin','src/tools/audio_device_probe.wang','--backend','native','--no-plugins','-o',$bin) 300
    Invoke-BeProcess "$bin/blackengine.exe" @() 60
} finally { Close-BeRunCache $run }
```

[探针](../src/tools/audio_device_probe.wang) 分别枚举输入和输出索引，调用 [waveInOpen](https://learn.microsoft.com/en-us/windows/win32/api/mmeapi/nf-mmeapi-waveinopen) 和 [waveOutOpen](https://learn.microsoft.com/en-us/windows/win32/api/mmeapi/nf-mmeapi-waveoutopen) 的 `WAVE_FORMAT_QUERY` 模式，句柄接收指针为空。每个方向至少有一个索引返回 0 才通过。正数是系统 `MMRESULT`，负值 -1、-2、-3 分别表示入口不可用、索引不可用、格式内存申请失败。

本机解释器和原生纯数据测试均为 3/3 通过。无声探针发现 `waveIn` 为 0 个设备，`waveOut` 为 1 个设备，输出索引 0 的 `WAVE_FORMAT_QUERY` 返回 0。由于没有录音设备，双向探针按预期明确报错 `WinMM input or output format unavailable`。目前只确认了输出格式查询成功。**实际采集与播放未验证**，也无法据此确认录音权限、独占冲突、端到端延迟或音质。

## 接入顺序

1. 用 `wave.count(true)` 枚举录音设备数量，`wave.count(false)` 枚举播放设备数量。索引从 0 开始，调用 `wave.query(capture,index)` 验证所选格式。设备发生变化时重新枚举，不自动改用默认设备。
2. 准备 `stream=duplex.create(4,4800,480)` 和 `system=audio.AudioNew(16,480)`，或者借用[业务模块工厂](business-modules.md) 中同等容量的对象。每块可选 1 至 4096 帧，不能超过输入流块长或输出混音器容量。队列深度为 2 至 16 块。480 帧为 10 毫秒，四块合计容纳 40 毫秒。
3. 只有用户主动授权后才调用 `wave.open_input(stream,index,480,4,owner,consent)`。传入 `false` 在设备枚举和打开之前拒绝采集。宿主负责取得授权并响应撤回，撤回时立即关闭设备。每个输入占用一个唯一正整数 `owner`，自动注册为 `voice` 麦克风，返回设备的 `source` 为该输入的代际句柄。本地监听与对外发送均默认关闭。若需要改变授权范围，先关闭并丢弃在途数据，重新打开后再启用所需的 `duplex.monitor` 或 `duplex.transmit`。
4. 需要播放时单独调用 `wave.open_output(stream,index,480,4)`。每个设备独立持有句柄和缓冲队列。多个输入可写入同一个流，每个流仅交给一个混音消费者，独立输出使用独立的流和混音器。打开后检查 `device.ready`，失败时读取 `device.error`，并处理下文的释放状态。
5. 在同一宿主线程定时调用 `wave.poll_input(device)`，再调用 `wave.poll_output(device,system)`。每次最多消费或提交一块，返回帧数，0 表示本轮无新帧，-1 表示失败。输出队列满时不会提前调用 `duplex.mix`。在下一次混音之前取走需要的分析数据。只采集而不播放时由宿主调用 `duplex.mix` 消费输入。不要忙等，建议定时器间隔小于块时长，每轮最多轮询队列深度次，遇 0 或 -1 停止本轮。
6. `device.transferred` 统计输入已读帧数或输出已提交帧数。静音、溢出与缺帧由 `Duplex` 处理。模块不进行设备时钟漂移补偿、重采样、回声消除或网络传输。

## 关闭和错误恢复

先停止轮询，再逐个调用 `wave.close(device)`，最后释放流和业务会话。输入关闭会同时撤销其麦克风槽位。打开、轮询遇错误时也会尝试自动关闭设备。

宿主通过 [WAVEHDR](https://learn.microsoft.com/en-us/windows/win32/api/mmeapi/ns-mmeapi-wavehdr) 的完成标志判断缓冲区是否归还。关闭时先调用 [waveInReset](https://learn.microsoft.com/en-us/windows/win32/api/mmeapi/nf-mmeapi-waveinreset) 或 [waveOutReset](https://learn.microsoft.com/en-us/windows/win32/api/mmeapi/nf-mmeapi-waveoutreset)，再逐块调用 [waveInUnprepareHeader](https://learn.microsoft.com/en-us/windows/win32/api/mmeapi/nf-mmeapi-waveinunprepareheader) 或 [waveOutUnprepareHeader](https://learn.microsoft.com/en-us/windows/win32/api/mmeapi/nf-mmeapi-waveoutunprepareheader)，完成设备关闭后才清零并释放内存。

`close` 可以重复执行。若返回 `false` 或 `device.pending` 为真，保留设备对象，展示 `release_error`，稍后在宿主定时器中限次重试。失败期间不能宣称设备已停止，不能复用、改写或手工释放设备的任何内部字段。驱动持续拒绝回收时应停止重开，并将故障上报给宿主。
