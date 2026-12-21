# wang-audio

[English](README.md) | 简体中文

WAV 头解析与音频格式魔数检测。

## API

- `Detect` 检测 WAV/MP3/OGG/FLAC/MIDI
- `ParseWav` 解析 fmt/data 块，返回声道、采样率、位深、字节率与时长
- `DurationMs` 快捷函数

## 测试

```bash
wang test libraries/wang-audio/tests/*.test.wang
wang test --native libraries/wang-audio/tests/*.test.wang
```
