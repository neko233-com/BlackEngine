# wang-grpc

[English](README.md) | 简体中文

Wang 的 gRPC 线协议辅助库，依赖 `wang-bytes`。

## 能力
- 帧格式 `[compressed:1][length:4 BE][payload]`
- `EncodeFrame` / `DecodeFrame` / `EncodeStream` / `DecodeStream`
- `MethodPath`，17 个状态码：`StatusName` / `StatusCode`、`IsRetryable`、`HttpStatusForGrpc`
- HTTP/2（RFC 7540）：`Http2EncodeFrame` / `Http2DecodeFrame` / `Http2DecodeStream`、SETTINGS（`Http2SettingsFrame`、`Http2ParseSettings`）、PING、WINDOW_UPDATE、RST_STREAM、GOAWAY、客户端 preface 与帧类型名
- HPACK（RFC 7541）：完整 61 项静态表、RFC Huffman 编解码、整数/字符串编码、indexed/literal/incremental indexing/never indexed、动态表大小更新与淘汰
- gRPC-over-HTTP/2：`GrpcRequestHeaders`、`GrpcResponseHeaders`、`GrpcTrailerHeaders`、`Http2GrpcRequestHeadersFrame`、`Http2GrpcMessageFrame`、`HpackEncode` / `HpackDecode`

## 测试
```bash
wang test tests/Grpc.test.wang
wang test --native tests/Grpc.test.wang
```

## 资源

- `src/resources/manifest.json`；`src/Resources.wang`：`ManifestJson`、`ValidateManifest`、`ValidateFrames(text)`
- `tests/resources/frames.hex`：帧测试资源，通过 `io.read_all` 加载；`tests/Resources.test.wang` 校验清单与帧
- 辅助：`ContentType()`、`TimeoutHeader(ms)`

边界：已实现协议级帧/HPACK 编解码与线协议辅助；TCP/TLS 传输、连接多路复用与完整 HTTP/2 流控状态机不属于本库范围。
