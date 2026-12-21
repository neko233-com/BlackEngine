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

## 资源

- `src/resources/manifest.json`；`src/Resources.wang`：`ManifestJson`、`ValidateManifest`、`DetectFormat(hex)`、`ValidateMedia(hex)`
- `tests/resources/tone.wav.hex`、`clip.mp4.hex` 通过 `io.read_all` 加载，由 `tests/Resources.test.wang` 校验
- 新增 API：`WavSamples16(hex)`、`ResampleList16(samples, fromRate, toRate)`
