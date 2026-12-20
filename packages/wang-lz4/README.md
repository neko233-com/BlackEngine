# wang-lz4

Pure Wang LZ4 raw block codec:

- `Compress(data: bytes) -> bytes` / `CompressHex(hex) -> string`
- `Decompress(data: bytes, maxOutput: int64) -> Decoded` / `DecompressHex`
- `Decoded { Ok, Bytes, ErrorAt }` with strict bounds, offset and output-cap checks.

Raw LZ4 blocks only; no frame header, checksums, dictionaries or streaming parser.