# wang-av

[English](README.md) | 简体中文

Wang 的音视频基础库，依赖 `wang-bytes`。

## 能力
- `WavPcm16(samples, sampleRate, channels)` / `ParseWav(hex)`
- `ResampleMono16(samples, fromRate, toRate)`
- `ListBoxes(hex)` / `HasBoxType(hex, typeHex)`（ISO BMFF 顶层 box）
- `MvhdDurationMs(hex)`（`moov/mvhd` v0/v1）

边界：容器与 PCM 头层级，不解码码流。

## 测试
```bash
wang test tests/Av.test.wang
wang test --native tests/Av.test.wang
```
