# wang-codec

English | [简体中文](README-CN.md)

Pure Wang binary/text codecs for wire protocols, saves and IDs.

- LEB128 varints: `Uleb128Hex` / `DecodeUleb128Hex`, `Sleb128Hex` / `DecodeSleb128Hex` with overflow guard and partial-read `Next`.
- ZigZag: `ZigZagEncode64` / `ZigZagDecode64`.
- Base58 (Bitcoin alphabet) with leading-zero preservation: `Base58EncodeHex` / `Base58Decode`.
- Base62 (`0-9A-Za-z`) with leading-zero preservation: `Base62EncodeHex` / `Base62Decode`.
- Decoders return `Ok`, `Bytes` and `ErrorAt`; invalid characters fail at the first bad index.

Limits: SLEB128 factors for full 10-byte int64 extremes overflow signed int64 math (values within 9-byte LEB range are exact); BaseX codecs use O(n^2) byte division and are intended for keys/tokens rather than megabyte blobs.
