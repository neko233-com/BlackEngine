---
name: blackengine-audio
description: BlackEngine 音频：确定性定点 PCM 混音器（AudioSystem/Mixer）、多路 PCM 输入与混音（Duplex，48 kHz 单声道 PCM16 十毫秒块）、AudioMixer 库、WAV 与波形预览、语音队列/按键讲话/多人语音（TeamVoice）。用于音效、BGM、混音总线、语音与音频诊断。
license: MIT
metadata:
  author: neko233-com
  version: "0.1.0"
---

# BlackEngine 音频

**Related skills:** `blackengine-audio-spec`（bgm/voice/sfx 命名、mp3 默认、三张配置表、Demo 占位与外包规范）、`game-creator`（音效/音乐设计）、`blackengine-platform-export`、`blackengine-testing`。

> 资产命名、格式、配置表与 Demo 占位先看 `blackengine-audio-spec`：三类 `bgm_`/`voice_`/`sfx_` 默认 mp3，Demo 不用电子合成音代替真实音频，只用 `data/audio/{bgm,voice,sfx}.json` 的 id 占位。

音频由纯 Wang 的确定性定点和混音层（`src/audio/`、`packages/blackengine-audiomixer`）与宿主设备层分开：引擎核心不打开设备，宿主负责采样/播放/权限/线程。

## 1. 模块地图

| 能力 | 入口 | 文档 |
| --- | --- | --- |
| 确定性 PCM 混音（总线/片段/音量/淡入淡出/叠加） | `packages/blackengine-audio-runtime/src/AudioSystem.wang`、`packages/blackengine-audio-runtime/src/Mixer.wang` | `docs/audio-system.md` |
| 多路 48 kHz 单声道 PCM16 输入混音（10 ms = 480 样本，限幅，交错立体声输出） | `src/audio/Duplex.wang` | `docs/audio-duplex.md` |
| 音量表 / 诊断 | `src/audio/*`、`docs/audio-meters.md`、`docs/audio-diagnostics.md` | `tools/audio-import.mjs`、`tests/AudioMeters.test.wang` |
| AudioMixer 官方库 | `packages/blackengine-audiomixer`、`BlackEngine-AudioMixer` | 包内 `README.md` |
| WAV 编解码/解析 | `packages/wang-audio`、`packages/wang-av` | `docs/official-libraries.md` |
| 波形/试听/音频工作室 | `docs/audio-waveform.md`、`docs/audio-studio.md` | `tools/audio-studio.ps1`、`tools/test-audio-studio.ps1` |
| 按键讲话 / 语音队列 / 多人语音 | `docs/voice-controls.md`、`docs/voice-queue.md`、`docs/team-voice.md`、`docs/audio-duplex.md` | `tools/test-team-voice.ps1`、`packages/` 语音相关 |

## 2. 规则

- 混音状态由 `AudioSystem` 实例持有。模块级常量用 `const` 声明。
- **定点 PCM**：内部样本/增益用整数定点（`docs/audio-system.md` 的 Fixed-point conventions）；不要用 `float64` 作为权威混音值。
- **不读时钟**：推进量由调用方按样本数/tick 传入（例如每次 480 样本 = 10 ms）；不读 `now_ms()`。
- **宿主边界**：`Duplex` 不打开设备、不申请权限、不重采样、不做回声消除/编码/网络；宿主负责授权、同线程写入→混音→读取，跨线程在宿主侧排队。
- **限幅**：叠加后统一限幅，输出小端交错立体声字节；不要绕过限幅器直接写宿主缓冲。
- **安全**：真实设备权限、麦克风录音与网络传输只在显式启用时发生；测试用合成静音输入，不录真实麦克风。

## 3. 工作流

1. 明确需求：音效池 / BGM / 多轨总线 / 实时语音？对应选择 `AudioSystem`、`AudioMixer`、`Duplex` 或 `TeamVoice`。
2. 资源：WAV 导入/校验用 `wang-audio` / `wang-av`；预览用波形工具；不要把解码器写进玩法代码。
3. 代码：按实例持有状态，输入样本块大小固定；变更增益/总线时注意在块边界生效。
4. 验收：
   - 混音确定性：同一输入两次渲染，输出字节/哈希一致。
   - 限幅/越界：过载输入被限幅而非回绕。
   - 语音：权限拒绝、失焦、设备切换、静音/取消路径明确报错或按约定处理。
5. 报告分开写：离线确定性混音（VM + native）、宿主设备播放、真实麦克风/网络（未验就写未验）。

## 4. 常用命令

```powershell
wang test packages/blackengine-audio-runtime/tests/AudioSystem.test.wang -j 2
wang test packages/blackengine-audio-runtime/tests/AudioSystem.test.wang -j 2 --native
wang test tests/AudioDuplex.test.wang -j 2
wang test packages/blackengine-audio-runtime/tests/AudioMixer.test.wang -j 2
pwsh -NoProfile -File tools/test-audio-studio.ps1
pwsh -NoProfile -File tools/test-audio-monitor.ps1
pwsh -NoProfile -File tools/test-team-voice.ps1
pwsh -NoProfile -File tools/test-wave-preview.ps1
pwsh -NoProfile -File tools/test-web-duplex.cjs
```

## 5. 常见坑

| 坑 | 修正 |
| --- | --- |
| 把设备初始化塞进 `AudioSystem` | 留在宿主层；核心只做确定性混音 |
| 在混音中读墙钟/随机 | 用传入的样本数推时间；随机音效变化在外部选择后写入 |
| 认为 `wav` 读写 = 播放 | 解析与播放分离；播放仍是宿主能力 |
| 用浮点累加样本导致 VM/native 尾数不同 | 用模块定点约定与整数运算 |
| 把合成输入测试说成麦克风实测 | 证据分开记录 |
