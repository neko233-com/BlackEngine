# Web 多轨播放和麦克风输入

`web/duplex.mjs` 是可选浏览器宿主，沿用 `web/audio.mjs` 的 BE5 音频库解码器。导入模块和创建宿主都不会启动音频设备。未导入的项目沿用原有播放器。模块不建立网络连接，也不保存录音。

## 最小接入

将两个模块部署在同一目录，使用浏览器允许麦克风和 AudioWorklet 的安全上下文。为启用播放和开启麦克风分别提供明确的用户操作。下例假设页面已准备好按钮、设备选择框以及本地 BE5 文件的 `Uint8Array`。

```js
import {createDuplex} from "./duplex.mjs"

const audio = createDuplex({
  maxInputs: 4,
  maxVoices: 32,
  onInputEnd(id, reason) { console.info(id, reason) }
})

enableButton.onclick = async () => {
  try {
    await audio.enable()
    audio.loadBank(bankBytes)
    audio.play(1, {channel:"bgm", loop:true, gain:0.5})
  } catch (error) { statusLabel.textContent = error.message }
}

let mic
startMicButton.onclick = async () => {
  try {
    mic = await audio.openInput("player1", deviceSelect.value, {pcm:true})
  } catch (error) { statusLabel.textContent = error.message }
}
cancelMicButton.onclick = () => audio.closeInput("player1")
monitorButton.onclick = () => mic?.monitor(true)
stopMonitorButton.onclick = () => mic?.monitor(false)
shutdownButton.onclick = () => audio.close()
```

调用 `enable()`、`devices()`、`openInput()` 或启用监听需要可见页面上的有效用户激活。直接从按钮事件调用，避免在用户操作和请求之间等待网络或定时器。设备授权可能被拒绝，调用方需显示错误并允许手动重试。浏览器隐藏设备名称时保留默认输入选项，不在后台申请权限。

## 播放

- `loadBank(bytes)` 校验并替换音频库，返回音频片段数量。加载失败保留原库，已播放的声音继续使用自己的音频缓冲区。
- `play(cue, {channel, loop, gain})` 返回独立声音句柄。通道支持 `bgm`、`sfx`、`ui` 和 `voice`，默认 `sfx`。声音达到上限后拒绝新请求，保留当前播放。默认 32 路，可设 1 至 128 路。自然播放结束和 `voice.stop()` 都会释放节点。
- `audio.setVolume("master",0.7)`、`audio.setMuted("voice",true)` 控制主总线或子总线。每个声音可调用 `voice.setVolume(0.4)`、`voice.setMuted(false)`。音量是 0 到 1 的线性增益。静音时可以调节恢复后的音量。

## 输入与转交

通过 `await audio.devices()` 获取音频输入列表。每个设备分别调用 `openInput(slot,deviceId,options)`。空设备 ID 使用系统默认设备，非空 ID 要求精确匹配。不同槽位可并发请求，宿主默认上限 4 路，可设 1 至 16 路。操作系统和浏览器也可能拒绝并发打开多个物理设备。

每路输入只接入自己的输出流和可选 PCM 读取器。默认没有通往扬声器的路径。用户主动开启 `input.monitor(true)` 后才会接入本地 `voice` 总线，建议佩戴耳机避免回授。关闭本地监听不影响输出流。要对流本身静音，请使用 `input.setMuted(true)`，它同时停用输入轨并清空 PCM 缓冲。输入增益使用 `input.setVolume(value)`。

经用户明确同意后，业务层可将 `input.stream` 交给自己的 WebRTC 连接。此处返回经过输入增益和静音控制的流，连接协商、发送方移除和网络授权由应用负责。不需要本地 PCM 时省略 `{pcm:true}` 即可跳过 AudioWorklet 加载。

```js
const [track] = mic.stream.getAudioTracks()
const sender = peerConnection.addTrack(track, mic.stream)
// 停止转发并关闭输入
peerConnection.removeTrack(sender)
mic.close()
```

## PCM 与资源管理

启用 `pcm` 后，`await input.readPCM(960)` 返回 `{pcm, dropped}`。其中 `pcm` 为单声道 48000 Hz 的 `Float32Array`，至多 960 个当前可用样本，少于 20 毫秒时不会补零。每次可请求 1 至 48000 个样本。同一输入只允许一个未完成读取，读取超时为 2 秒。音频线程持有一秒的环形缓冲，满时覆盖最早的数据，`dropped` 记录上次读取以来被覆盖的样本数。请按应用的处理节奏读取，避免空轮询。

音频上下文必须能提供 48000 Hz。无法创建该采样率或加载请求的处理器时会明确失败。PCM 路径使用同一个 `duplex.mjs` 作为工作线程模块，需允许它及同目录的 `audio.mjs` 被加载。

- `audio.closeInput(slot)` 同时支持取消待授权请求和关闭活动输入。`input.close()` 只会关闭对应实例，不会关闭后来复用该槽位的输入。浏览器权限框可能继续显示。超过 60 秒未完成会超时，晚到的流会立即停止。每个宿主最多保留 16 个尚未收到浏览器结果的请求。
- 设备轨道结束或处理器报错时自动释放相应分支。活跃输入结束后会通知 `onInputEnd(id,reason)`，原因可为 `closed`、`disconnected`、`processor-error` 或 `disabled`。
- 页面隐藏、离开页面或调用 `await audio.disable()` 时停止输入和所有声音，关闭音频上下文并释放当前音频库。回到页面需用户重新启用、加载音频库并手动开启输入。`await audio.close()` 永久关闭实例，可重复调用。

## 模拟验证

```powershell
. ./scripts/guard.ps1
Invoke-BeProcess (Get-Command node.exe).Source @('web/verify-duplex.mjs') 45
```

测试通过模拟的设备、权限请求、节点和工作线程端口，验证播放、并发取消、迟到授权、断开、PCM 溢出及资源回收。测试不采集主机音频。物理设备兼容性、浏览器授权界面和实际网络通话仍需另行验证。

## Edge 假设备集成验证

在已安装 Microsoft Edge 和 Playwright Core 的 Windows 环境中，将现有 `playwright-core` 目录的绝对路径作为第一个参数传入，或设置 `BE_PLAYWRIGHT_CORE`。脚本不下载浏览器或依赖。

```powershell
. ./scripts/guard.ps1
$env:BE_PLAYWRIGHT_CORE = Join-Path $env:LOCALAPPDATA 'npm-cache/_npx/e41f203b7505f1fb/node_modules/playwright-core'
Invoke-BeProcess (Get-Command node.exe).Source @('tools/test-web-duplex.cjs') 75
```

脚本启动临时无头 Edge，仅在回环地址的随机端口提供测试页和两个音频模块。浏览器进程必须带有 `--use-fake-device-for-media-stream`、`--use-fake-ui-for-media-stream` 与 `--mute-audio`。脚本核对实际启动参数，然后只给本地测试源授权。只能按精确设备 ID 打开明确带 Fake 标记的输入。缺少标记时测试失败，禁止回退到默认麦克风。

测试先验证用户操作前无法启动采集，再通过页面按钮启用 48 kHz 上下文与假输入，读取真实 AudioWorklet 返回的至少 1920 个有限浮点样本，检查静音、轨道结束、重复关闭和上下文释放。全程不接通监听、不播放音频、不写入 PCM 文件。测试结果只报告样本计数、采样率和丢弃计数。它不能替代物理麦克风或通话质量验收。
