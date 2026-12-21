# wang-archive

English | [简体中文](README-CN.md)

ZIP/ZIP64 archive reader/writer for **stored (method 0)** and **DEFLATE (method 8)** entries, with legacy ZipCrypto decryption and CRC32.

## APIs

- `NewZip` / `AddStored` / `AddDeflated` / `Build` create ZIP local headers, central directory and EOCD. `AddDeflated` uses deterministic fixed-Huffman DEFLATE. `Build` emits ZIP64 records automatically when entry count, offsets, compressed size, or uncompressed size cross classic limits; `EnableZip64` forces ZIP64 metadata for small archives and tooling tests.
- `Parse` reads EOCD, ZIP64 locator/record and central-directory ZIP64 extras, locates local data through local headers, validates sizes/CRC32, and decompresses method-8 entries with [`wang-deflate`](https://github.com/neko233-com/wang-deflate).
- `ParseWithPassword(hex, password)` decrypts legacy ZipCrypto entries and verifies the 12-byte encryption header plus final CRC. AES encrypted entries are explicitly rejected.
- `Find` returns an entry's decoded data hex by name.
- `Crc32` computes the ZIP CRC32 check value over hex bytes.
- `src/Resources.wang` validates the embedded manifest and ZIP fixtures.

## Scope

DEFLATE writing uses a deterministic greedy LZ77 + fixed-Huffman encoder rather than an optimal-ratio/dynamic-Huffman compressor. ZipCrypto decryption is provided for legacy archive recovery; ZipCrypto is weak and encrypted writing is intentionally not exposed. AES/ZIP encryption, split/spanned archives, ZIP modifications after build, and data-descriptor streaming output are not implemented. Directory entries with zero uncompressed size are accepted.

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
