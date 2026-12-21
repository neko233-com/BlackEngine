# wang-websocket

English | [简体中文](README-CN.md)

RFC 6455 WebSocket handshake and frame codec.

## APIs

- `AcceptKey` SHA-1 handshake key derivation (RFC vector tested)
- `EncodeFrame/DecodeFrame` with mask XOR, ping/pong/close and payload lengths
- Hex-string based API for embedding in any transport

## Test

```bash
wang test libraries/wang-websocket/tests/*.test.wang
wang test --native libraries/wang-websocket/tests/*.test.wang
```
