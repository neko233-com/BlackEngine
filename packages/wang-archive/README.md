# wang-archive

English | [简体中文](README-CN.md)

ZIP archive reader/writer for **stored (method 0)** and **DEFLATE (method 8)** entries, plus CRC32.

## APIs

- `NewZip` / `AddStored` / `AddDeflated` / `Build` create ZIP local headers, central directory and EOCD. `AddDeflated` uses deterministic fixed-Huffman DEFLATE.
- `Parse` reads the central directory, locates local data through local headers, validates sizes/CRC32, and decompresses method-8 entries with [`wang-deflate`](https://github.com/neko233-com/wang-deflate).
- `Find` returns an entry's decoded data hex by name.
- `Crc32` computes the ZIP CRC32 check value over hex bytes.
- `src/Resources.wang` validates the embedded manifest and ZIP fixtures.

## Scope

DEFLATE writing uses a deterministic greedy LZ77 + fixed-Huffman encoder rather than an optimal-ratio compressor. ZIP64, encrypted ZIP, split archives and archive mutations are not implemented. Directory entries with zero uncompressed size are accepted.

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
