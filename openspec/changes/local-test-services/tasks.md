## 1. Opt-in developer services and explicit HTTP updates

- [x] 1.1 Serve signed update object names with bounded local access
- [x] 1.2 Test HTTP and HTTPS success and rejection
- [x] 1.3 Verify a two-player WebSocket test room

## 验证（2026-12-12，Windows x64）

pwsh -NoProfile -File tools/test-bundle.ps1：本机 HTTP BE1/BE4 签名 GET、各一次告警、错钥拒绝、无 TLS 降级，回环 HTTPS 53 次请求，签名失败、恢复与离线均通过。pwsh -NoProfile -File tools/test-sync.ps1：两个回环房间，frame/state、越权与异常输入拒绝、重连和停止后释放端点通过。此为开发服务与更新脚本测试，不表示每个设备都通过公网 TLS。
