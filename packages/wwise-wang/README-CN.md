# wwise-wang

[English](README.md) | 简体中文

Wang 的 Wwise 资源辅助库，依赖 `wang-bytes`，第三方库（`-wang` 后缀）。

## 能力
- `ParseWemHeader`：RIFF/RIFX WEM 头（PCM/ADPCM/Vorbis、声道、采样率、位深、data 偏移/长度、时长 ms）
- `IsBnk`、`ListBnkChunks`、`HasBnkChunk`、`BnkVersion`、`BnkSoundBankId`
- `Fnv1_32`：小写 32 位 FNV-1 short ID 哈希

边界：仅头/块解析，不解码 Vorbis/ADPCM，不解析 HIRC。

## 测试
```bash
wang test tests/Wwise.test.wang
wang test --native tests/Wwise.test.wang
```

## 资源

- `src/resources/manifest.json`；`src/Resources.wang`：`ManifestJson`、`ValidateManifest`、`ValidateAsset(hex)`
- `tests/resources/sample.wem.hex`、`sample.bnk.hex` 通过 `io.read_all` 加载，由 `tests/Resources.test.wang` 校验
