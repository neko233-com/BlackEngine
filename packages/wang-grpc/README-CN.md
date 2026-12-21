# wang-grpc

[English](README.md) | 简体中文

Wang 的 gRPC 线协议辅助库，依赖 `wang-bytes`。

## 能力
- 帧格式 `[compressed:1][length:4 BE][payload]`
- `EncodeFrame` / `DecodeFrame` / `EncodeStream` / `DecodeStream`
- `MethodPath`，17 个状态码：`StatusName` / `StatusCode`、`IsRetryable`、`HttpStatusForGrpc`

## 测试
```bash
wang test tests/Grpc.test.wang
wang test --native tests/Grpc.test.wang
```

## 资源

- `src/resources/manifest.json`；`src/Resources.wang`：`ManifestJson`、`ValidateManifest`、`ValidateFrames(text)`
- `tests/resources/frames.hex`：帧测试资源，通过 `io.read_all` 加载；`tests/Resources.test.wang` 校验清单与帧
- 辅助：`ContentType()`、`TimeoutHeader(ms)`
