# wang-grpc

English | [简体中文](README-CN.md)

gRPC wire helpers for Wang, built on `wang-bytes`.

## Features
- Framing `[compressed:1][length:4 BE][payload]`
- `EncodeFrame` / `DecodeFrame` / `EncodeStream` / `DecodeStream`
- `MethodPath`, 17 status codes via `StatusName` / `StatusCode`, `IsRetryable`, `HttpStatusForGrpc`
- HTTP/2 (RFC 7540): `Http2EncodeFrame` / `Http2DecodeFrame` / `Http2DecodeStream`, SETTINGS (`Http2SettingsFrame`, `Http2ParseSettings`), PING, WINDOW_UPDATE, RST_STREAM, GOAWAY, client preface, frame type names
- HPACK (RFC 7541): full 61-entry static table, RFC Huffman encoder/decoder, integer/string codecs, indexed/literal/incremental-indexing/never-indexed representations, dynamic table with size updates and eviction
- gRPC-over-HTTP/2: `GrpcRequestHeaders`, `GrpcResponseHeaders`, `GrpcTrailerHeaders`, `Http2GrpcRequestHeadersFrame`, `Http2GrpcMessageFrame`, `HpackEncode` / `HpackDecode`

## Test
```bash
wang test tests/Grpc.test.wang
wang test --native tests/Grpc.test.wang
```

## Resources

- `src/resources/manifest.json`; `src/Resources.wang`: `ManifestJson`, `ValidateManifest`, `ValidateFrames(text)`
- `tests/resources/frames.hex`: frame fixtures loaded via `io.read_all`; `tests/Resources.test.wang` validates manifest and frames
- Helpers: `ContentType()`, `TimeoutHeader(ms)`

Validation is protocol-level: frame/HPACK codecs and wire helpers are implemented; TCP/TLS transport, connection multiplexing and HTTP/2 flow-control state machines are outside this library's scope.
