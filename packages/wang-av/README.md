# wang-av

English | [简体中文](README-CN.md)

Audio/video basics for Wang, built on `wang-bytes`.

## Features
- `WavPcm16(samples, sampleRate, channels)` / `ParseWav(hex)`
- `ResampleMono16(samples, fromRate, toRate)`
- `ListBoxes(hex)` / `HasBoxType(hex, typeHex)` (ISO BMFF top-level boxes)
- `MvhdDurationMs(hex)` (`moov/mvhd` v0/v1)

Scope: container/PCM header level; no codec decoding.

## Test
```bash
wang test tests/Av.test.wang
wang test --native tests/Av.test.wang
```
