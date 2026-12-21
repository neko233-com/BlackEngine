# wang-archive

[English](README.md) | 简体中文

支持 **stored（method 0）**、**DEFLATE（method 8）**、ZIP64 结构、传统 ZipCrypto 解密与 **WinZip AES-128/192/256（AE-2）读写**的 ZIP 库，并提供 CRC32。

## API

- `NewZip` / `AddStored` / `AddDeflated` / `Build`：生成 ZIP local header、central directory 和 EOCD；`AddDeflated` 使用确定性 fixed-Huffman DEFLATE。条目数、偏移、压缩前/后大小超过经典 ZIP 限制时自动生成 ZIP64；`EnableZip64` 可对小归档强制启用 ZIP64 元数据，便于工具链验证。
- `Parse`：读取 EOCD、ZIP64 locator/record 与 central directory ZIP64 extra，通过 local header 定位数据，校验长度与 CRC32，并使用 [`wang-deflate`](https://github.com/neko233-com/wang-deflate) 解压 method 8。
- `AddAesStored(password, name, dataHash, strength)` / `AddAesDeflated(password, name, dataHash, strength)`：写出 WinZip AES AE-2 条目（strength 1/2/3 对应 AES-128/192/256，PBKDF2-HMAC-SHA1 1000 次，AES-CTR 小端计数器，10 字节 HMAC-SHA1）。
- `ParseWithPassword(hex, password)`：支持传统 ZipCrypto 与 WinZip AES AE-1/AE-2 解密，校验口令验证值、HMAC-SHA1 认证码、长度与 CRC32。
- `Find`：按名称返回条目解压后的 hex 数据。
- `Crc32`：按 hex 字节计算 ZIP CRC32。
- `src/Resources.wang`：校验内置清单和 ZIP 测试夹具。

### XZ 容器

`XzIsXz(hex)`、`XzCompress(dataHex)`、`XzDecompress(hex)`、`XzDecompressResult(hex)` 支持 `.xz` 流容器（stream header、block header、index、footer、CRC）。编码端使用 **LZMA2 未压缩 chunk** 生成合法 `.xz` 文件（不做熵编码压缩），已通过 Python liblzma 校验；解码端支持未压缩 LZMA2 chunk，遇到压缩 chunk 返回 `compressed_lzma2_chunk_unsupported`。`tests/resources/xz_sample.xz.hex` 为经 liblzma 验证的 1500 字节样本。

### Zstd 帧容器

`ZstdIsZstd(hex)`、`ZstdCompress(dataHex)`、`ZstdDecompress(hex)`、`ZstdDecompressResult(hex)` 支持 Zstandard 帧。编码端使用 **raw 与 RLE block** 生成合法帧（已用 `zstd` CLI 验证）；解码端支持 raw/RLE block 并跳过可选 content checksum，遇到熵编码压缩 block 返回 `compressed_zstd_block_unsupported`。`tests/resources/zstd_sample.zst.hex` 为 `zstd` CLI 生成夹具。

### Brotli 流容器

`BrotliIsBrotli(hex)`、`BrotliCompress(dataHex)`、`BrotliDecompress(hex)`、`BrotliDecompressResult(hex)` 支持 RFC 7932 流的 **uncompressed meta-block** 读写（已用 `brotli` CLI 验证）；压缩 meta-block 返回 `compressed_meta_block_unsupported`。`tests/resources/brotli_sample.br.hex` 为 `brotli` CLI 夹具。

## 边界

XZ 目前仅为容器层，不含 LZMA2 区间编码器/字典压缩；Zstd 仅为 raw/RLE 帧容器，不含 FSE/Huffman 压缩块。

DEFLATE 写入采用确定性 greedy LZ77 + fixed-Huffman，不是动态 Huffman/最优压缩率实现。传统 ZipCrypto 仅提供**解密**用于旧包恢复；该算法本身较弱，因此不提供加密写出。WinZip AES AE-2 写出与 AE-1/AE-2 读取已支持；分卷、构建后归档修改和 data descriptor 流式输出尚未实现。长度为 0 的目录条目允许存在。

默认资源位于 `src/resources/`；仅测试使用的 ZIP 夹具位于 `tests/resources/`。

## 测试

```bash
wang test tests/Archive.test.wang
wang test tests/Resources.test.wang
wang test --native tests/Archive.test.wang
wang test --native tests/Resources.test.wang
```

## 许可证

MIT。
