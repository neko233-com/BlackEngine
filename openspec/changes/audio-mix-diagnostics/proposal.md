## Why

音乐、音效、配音和多人语音同时出现时，总线限幅会遮住局部过载。创作者需要找到最早出问题的音轨和时间点，自动化也需要同一组可复验的样本。

## What Changes

增加可关闭的分轨峰值、授权感知的会话统计、离线多文件混音、可选立体声 WAV 导出和编辑器 F8 音频时间轴。

## Capabilities

### New Capabilities

- `audio-mix-diagnostics` 提供混音器统计、命令行回放与编辑器可视化。

## Impact

覆盖 src/audio、src/tools、tools/be.ps1 和 editor 工作区。开启分析不会自动访问录音硬件、网络或系统输出设备。
