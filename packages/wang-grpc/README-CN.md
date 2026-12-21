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
