# wang-deflate

[简体中文](README-CN.md) | English

Pure-Wang decompression for **raw DEFLATE (RFC 1951)**, **zlib (RFC 1950)**, and **gzip (RFC 1952)**.

`wang-deflate` is a second-party Wang ecosystem library. It operates on lowercase hex byte windows and validates zlib Adler-32 and gzip CRC32/ISIZE trailers through [`wang-crc`](https://github.com/neko233-com/wang-crc).

## Status

v0.1.0 implements decompression only:

- Stored, fixed-Huffman, and dynamic-Huffman DEFLATE blocks
- LZ77 length/distance copies, including overlapping back-references
- zlib header and Adler-32 verification
- gzip header parsing for FEXTRA, FNAME, FCOMMENT, and FHCRC layout skipping
- gzip CRC32 and original-size verification
- Embedded resource manifest and test fixtures

Compression, gzip/zlib writing, dictionary presets, and ZIP archive integration are not part of this package's writer API yet. ZIP method 8 is handled by `wang-archive`.

## Usage

```wang
import deflate;

let raw = deflate.InflateRaw(compressedHex, -1);
if (!raw.Ok) {
    panic(raw.Error);
}

let z = deflate.InflateZlib(zlibHex);
let g = deflate.InflateGzip(gzipHex);
```

`InflateRaw` accepts an expected uncompressed byte count. Pass `-1` when the size is unknown. The returned `Hex` is lowercase uncompressed data; `ConsumedBytes` is the number of compressed-stream bytes consumed.

## Resources

- Default manifest: `src/resources/manifest.json`
- Manifest/resource validation: `src/Resources.wang`
- Test fixtures: `tests/resources/`
- Resource tests: `tests/Resources.test.wang`

Fixtures include dynamic, fixed-Huffman, stored, zlib, gzip, expected plaintext hex, and a deliberately corrupted gzip CRC.

## Test

```bash
wang test tests/Deflate.test.wang
wang test tests/Resources.test.wang
wang test --native tests/Deflate.test.wang
wang test --native tests/Resources.test.wang
```

## License

MIT. See [LICENSE](LICENSE).
