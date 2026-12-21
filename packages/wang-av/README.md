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

## Resources

- `src/resources/manifest.json`; `src/Resources.wang`: `ManifestJson`, `ValidateManifest`, `DetectFormat(hex)`, `ValidateMedia(hex)`
- `tests/resources/tone.wav.hex`, `clip.mp4.hex` loaded via `io.read_all`; covered by `tests/Resources.test.wang`
- Additional API: `WavSamples16(hex)`, `ResampleList16(samples, fromRate, toRate)`
