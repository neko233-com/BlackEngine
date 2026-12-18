## ADDED Requirements

### Requirement: Deterministic zlib compression and decoding
`Deflate.ZlibCompress` SHALL emit a deterministic RFC 1950 stream and `Inflate.ZlibDecompress` SHALL decode stored, fixed-Huffman and dynamic-Huffman RFC 1951 blocks within a caller-provided output bound.

#### Scenario: Roundtrip matches byte for byte
- **WHEN** a byte list is compressed with `ZlibCompress` and decoded with `ZlibDecompress` with sufficient `maxOutput`
- **THEN** `ok` is true and decoded data equals the input exactly

#### Scenario: Output limit is enforced
- **WHEN** `maxOutput` is smaller than the decoded payload
- **THEN** `ok` is false with error `limit` and no further bytes are appended

### Requirement: Compact RGBA PNG encoding
`Png.EncodeRgbaCompressed` SHALL write color type 6 RGBA PNG using adaptive per-row filtering (None/Sub/Up/Average/Paeth) and the zlib compressor, producing smaller output than `Png.EncodeRgba`.

#### Scenario: Pixels survive compression
- **WHEN** an RGBA image is encoded with `EncodeRgbaCompressed` and decoded
- **THEN** dimensions and every RGBA byte match the input and output is smaller than the stored-block encoding

#### Scenario: Deterministic output
- **WHEN** the same image is encoded twice
- **THEN** both byte streams are identical

### Requirement: Baseline JPEG encoding
`Jpeg.EncodeRgb` SHALL emit a baseline sequential JFIF stream with YCbCr 4:2:0 sampling, quality-scaled standard quant tables and canonical Huffman tables that never assign the all-ones code slot.

#### Scenario: Valid JPEG markers and dimensions
- **WHEN** any RGB buffer is encoded
- **THEN** the stream starts with SOI, ends with EOI, contains SOF0/DHT/DQT/SOS markers, and SOF0 dimensions equal width and height

#### Scenario: Flat image single-symbol tables
- **WHEN** a flat image produces only one DC/AC symbol
- **THEN** the encoder still writes a spec-valid Huffman table and a decodable entropy stream