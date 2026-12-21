# wang-av

English | [简体中文](README-CN.md)

Audio/video basics for Wang, built on `wang-bytes`.

## Features
- `WavPcm16(samples, sampleRate, channels)` / `ParseWav(hex)`
- `ResampleMono16(samples, fromRate, toRate)`
- `ListBoxes(hex)` / `HasBoxType(hex, typeHex)` (ISO BMFF top-level boxes)
- `MvhdDurationMs(hex)` (`moov/mvhd` v0/v1)
- AAC: `ParseAdts(hex, bytePos)` / `AdtsFrames(hex)` (profile, sample rate, channels, frame length, raw blocks, sample count), `ParseAudioSpecificConfig(hex)` (audio object type, sample rate, channel config), `AacSampleRate(index)`
- H.264: `ParseAnnexB(hex)` (3/4-byte start codes, NAL types/ref-idc), `ParseSps(payload)` (profile/level, dimensions, chroma, frame_mbs_only, VUI timing FPS), `ParsePpsId`, `ParseAvcConfig` (avcC SPS/PPS/NAL length size), `AvccToAnnexB` / `AnnexBToAvcc`, `HasIdrFrame`

Scope: container/PCM and AAC/H.264 bitstream-parameter level (headers, parameter sets, frame/NAL framing, AVCC/Annex B conversion). AAC MDCT/Huffman spectral decoding and H.264 macroblock/pixel decoding are not implemented; use `wang-codec`/platform decoders for sample reconstruction.

## Test
```bash
wang test tests/Av.test.wang
wang test --native tests/Av.test.wang
```

## Resources

- `src/resources/manifest.json`; `src/Resources.wang`: `ManifestJson`, `ValidateManifest`, `DetectFormat(hex)`, `ValidateMedia(hex)`
- `tests/resources/tone.wav.hex`, `clip.mp4.hex` loaded via `io.read_all`; covered by `tests/Resources.test.wang`
- Additional API: `WavSamples16(hex)`, `ResampleList16(samples, fromRate, toRate)`
