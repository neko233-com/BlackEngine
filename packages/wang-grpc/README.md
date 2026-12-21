# wang-grpc

English | [简体中文](README-CN.md)

gRPC wire helpers for Wang, built on `wang-bytes`.

## Features
- Framing `[compressed:1][length:4 BE][payload]`
- `EncodeFrame` / `DecodeFrame` / `EncodeStream` / `DecodeStream`
- `MethodPath`, 17 status codes via `StatusName` / `StatusCode`, `IsRetryable`, `HttpStatusForGrpc`

## Test
```bash
wang test tests/Grpc.test.wang
wang test --native tests/Grpc.test.wang
```

## Resources

- `src/resources/manifest.json`; `src/Resources.wang`: `ManifestJson`, `ValidateManifest`, `ValidateFrames(text)`
- `tests/resources/frames.hex`: frame fixtures loaded via `io.read_all`; `tests/Resources.test.wang` validates manifest and frames
- Helpers: `ContentType()`, `TimeoutHeader(ms)`
