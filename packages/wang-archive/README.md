# wang-archive

English | [简体中文](README-CN.md)

ZIP/ZIP64 archive reader/writer for **stored (method 0)** and **DEFLATE (method 8)** entries, with legacy ZipCrypto decryption, **WinZip AES-128/192/256 (AE-2) read/write** and CRC32.

## APIs

- `NewZip` / `AddStored` / `AddDeflated` / `Build` create ZIP local headers, central directory and EOCD. `AddDeflated` uses deterministic fixed-Huffman DEFLATE. `Build` emits ZIP64 records automatically when entry count, offsets, compressed size, or uncompressed size cross classic limits; `EnableZip64` forces ZIP64 metadata for small archives and tooling tests.
- `Parse` reads EOCD, ZIP64 locator/record and central-directory ZIP64 extras, locates local data through local headers, validates sizes/CRC32, and decompresses method-8 entries with [`wang-deflate`](https://github.com/neko233-com/wang-deflate).
- `AddAesStored(password, name, dataHash, strength)` / `AddAesDeflated(password, name, dataHash, strength)` write WinZip AES AE-2 entries (strength 1/2/3 = AES-128/192/256, PBKDF2-HMAC-SHA1 1000 iterations, AES-CTR little-endian counter, 10-byte HMAC-SHA1).
- `ParseWithPassword(hex, password)` decrypts both legacy ZipCrypto entries and WinZip AES AE-1/AE-2 entries, verifying password verifier, HMAC-SHA1 authentication code, sizes and CRC32.
- `Find` returns an entry's decoded data hex by name.
- `Crc32` computes the ZIP CRC32 check value over hex bytes.
- `src/Resources.wang` validates the embedded manifest and ZIP fixtures.

### XZ container

`XzIsXz(hex)`, `XzCompress(dataHex)`, `XzDecompress(hex)` and `XzDecompressResult(hex)` read/write the `.xz` stream container (stream header, block header, index, footer, CRCs). The encoder emits valid `.xz` files using **LZMA2 uncompressed chunks** (no entropy compression), verified against Python liblzma. The decoder supports uncompressed LZMA2 chunks and returns `compressed_lzma2_chunk_unsupported` for compressed LZMA2 chunks. `tests/resources/xz_sample.xz.hex` holds a 1500-byte sample validated by liblzma.

### Zstd frame container

`ZstdIsZstd(hex)`, `ZstdCompress(dataHex)`, `ZstdDecompress(hex)` and `ZstdDecompressResult(hex)` read/write Zstandard frames. The encoder emits valid frames using **raw and RLE blocks** (verified against the `zstd` CLI). The decoder handles raw/RLE blocks and skips the optional content checksum; entropy-compressed blocks return `compressed_zstd_block_unsupported`. `tests/resources/zstd_sample.zst.hex` is a `zstd` CLI-produced fixture.

### Brotli stream container

`BrotliIsBrotli(hex)`, `BrotliCompress(dataHex)`, `BrotliDecompress(hex)` and `BrotliDecompressResult(hex)` read/write RFC 7932 streams built from **uncompressed meta-blocks** (verified with the `brotli` CLI). Compressed meta-blocks return `compressed_meta_block_unsupported`. `tests/resources/brotli_sample.br.hex` is a `brotli` CLI fixture.

## Scope

XZ compression is container-only (no LZMA2 range coder/dictionary compression); Zstd is a raw/RLE frame container without FSE/Huffman-compressed blocks.

DEFLATE writing uses a deterministic greedy LZ77 + fixed-Huffman encoder rather than an optimal-ratio/dynamic-Huffman compressor. ZipCrypto decryption is provided for legacy archive recovery; ZipCrypto is weak and encrypted writing is intentionally not exposed. WinZip AES AE-2 writing and AE-1/AE-2 reading are supported; split/spanned archives, ZIP modifications after build, and data-descriptor streaming output are not implemented. Directory entries with zero uncompressed size are accepted.

Default resources live in `src/resources/`; test-only ZIP fixtures live in `tests/resources/`.

## Test

```bash
wang test tests/Archive.test.wang
wang test tests/Resources.test.wang
wang test --native tests/Archive.test.wang
wang test --native tests/Resources.test.wang
```

## License

MIT.
