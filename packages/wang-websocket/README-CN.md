# wang-websocket

[English](README.md) | 简体中文

RFC 6455 WebSocket 握手与帧编解码。

## API

- `AcceptKey` SHA-1 握手密钥计算（RFC 向量校验）
- `EncodeFrame/DecodeFrame` 支持 mask XOR、ping/pong/close 与长度字段
- 基于 hex 字符串，便于嵌入任意传输层

## 测试

```bash
wang test libraries/wang-websocket/tests/*.test.wang
wang test --native libraries/wang-websocket/tests/*.test.wang
```
