# wwise-wang

English | [简体中文](README-CN.md)

Wwise asset helpers for Wang, built on `wang-bytes`. Third-party library (`-wang` suffix).

## Features
- `ParseWemHeader`: RIFF/RIFX WEM header (PCM/ADPCM/Vorbis tag, channels, rate, bits, data offset/size, duration ms)
- `IsBnk`, `ListBnkChunks`, `HasBnkChunk`, `BnkVersion`, `BnkSoundBankId`
- `Fnv1_32`: lowercase 32-bit FNV-1 short-ID hash

Scope: header/chunk parsing only; no Vorbis/ADPCM decoding or HIRC objects.

## Test
```bash
wang test tests/Wwise.test.wang
wang test --native tests/Wwise.test.wang
```
