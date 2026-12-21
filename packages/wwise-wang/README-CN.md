# wwise-wang

[English](README.md) | 简体中文

Wang 的 Wwise 资源辅助库，依赖 `wang-bytes`，第三方库（`-wang` 后缀）。

## 能力
- `ParseWemHeader`：RIFF/RIFX WEM 头（PCM/ADPCM/Vorbis、声道、采样率、位深、data 偏移/长度、时长 ms）
- `IsBnk`、`ListBnkChunks`、`HasBnkChunk`、`BnkVersion`、`BnkSoundBankId`
- `Fnv1_32`：小写 32 位 FNV-1 short ID 哈希
- `WemSamples16(hex)`：解码 WEM data 为交错有符号 PCM16（支持 PCM 8/16/24/32 位、Microsoft/Wwise IMA ADPCM format tag 2、单/双声道块布局）
- `WemToPcm16Wav(hex)`：导出标准 RIFF PCM16 WAV hex
- `ListHircObjects(bnkHex)` / `HircTypeName(type)`：解析 BNK `HIRC` 段为带类型对象（sound/event/container/actor-mixer/audio-bus/music 等），`HircObject` 提供类型、类型名、负载偏移与大小

边界：支持 WEM PCM/IMA-ADPCM 解码、WAV 导出、BNK/HIRC 列表；不内置 Vorbis WEM（0xFFFF）解码；HIRC 负载仅按对象表列出类型/大小/偏移，不做逐字段语义解码。

## 测试
```bash
wang test tests/Wwise.test.wang
wang test --native tests/Wwise.test.wang
```

## 资源

- `src/resources/manifest.json`；`src/Resources.wang`：`ManifestJson`、`ValidateManifest`、`ValidateAsset(hex)`
- `tests/resources/sample.wem.hex`、`sample.bnk.hex` 通过 `io.read_all` 加载，由 `tests/Resources.test.wang` 校验
