# wwise-wang

English | [简体中文](README-CN.md)

Wwise asset helpers for Wang, built on `wang-bytes`. Third-party library (`-wang` suffix).

## Features
- `ParseWemHeader`: RIFF/RIFX WEM header (PCM/ADPCM/Vorbis tag, channels, rate, bits, data offset/size, duration ms)
- `IsBnk`, `ListBnkChunks`, `HasBnkChunk`, `BnkVersion`, `BnkSoundBankId`
- `Fnv1_32`: lowercase 32-bit FNV-1 short-ID hash
- `WemSamples16(hex)`: decode WEM data to interleaved signed PCM16 samples (PCM 8/16/24/32-bit, Microsoft/Wwise IMA ADPCM format tag 2, mono/stereo block layout)
- `WemToPcm16Wav(hex)`: export decoded WEM as canonical RIFF PCM16 WAV hex
- `ListHircObjects(bnkHex)` / `HircTypeName(type)`: parse BNK `HIRC` section into typed objects (sound/event/container/actor-mixer/audio-bus/music/...); `HircObject` gives type, type name, payload offset and size

Scope: WEM PCM/IMA-ADPCM decoding, WAV export, BNK/HIRC inspection. Vorbis WEM (format 0xFFFF) decoding is not built in (requires a Vorbis decoder); HIRC object payloads are listed by type/size/offset, not semantically decoded beyond the object table.

## Test
```bash
wang test tests/Wwise.test.wang
wang test --native tests/Wwise.test.wang
```

## Resources

- `src/resources/manifest.json`; `src/Resources.wang`: `ManifestJson`, `ValidateManifest`, `ValidateAsset(hex)`
- `tests/resources/sample.wem.hex`, `sample.bnk.hex` loaded via `io.read_all`; covered by `tests/Resources.test.wang`
