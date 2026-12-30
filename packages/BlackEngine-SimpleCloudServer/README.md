# BlackEngine-SimpleCloudServer

This module is a bounded game-service client (JSON, ByteMsg233 and protobuf request/response codecs). It is not a hosted cloud service or a general HTTP/TLS implementation.

Requires Wang 1.0.11 and BlackEngine >=0.5.0. The stock `CWANG=0` client uses checked logical `Net` handles, numeric IPv4 / localhost, one short-lived connection per request, a monotonic absolute deadline, bounded receive/send windows, and checked pending-connect promotion or close. Bearer credentials are refused before any nonloopback plaintext connection; anonymous nonloopback HTTP is untrusted transport. There is no TLS or DNS fallback. Response headers and bodies are bounded (8 KiB and 256 KiB). No coroutine throughput or production service claim.

The listener and accepted-stream utilities still use the official 1.0.11 `Net.TcpSetNonblocking` Void API. A host OS mode-change failure can trap before the helper returns; there is no recoverable setter or general exception cleanup in this compiler. Normal explicit close is tested, but immediate cleanup of this rare configuration failure is **not** guaranteed by this module. A future checked `Net.TryTcpSetNonblocking` result is needed; do not reintroduce raw pointers or a C toolchain fallback. The HTTP client itself uses checked Start/Finish and does not use that setter.

Local synthetic tests: `tests/Tcp.test.wang`, `tests/Http.test.wang`, `tests/Client.test.wang`. Use official Wang 1.0.11 and `CWANG=0` in source VM, WBC and Native with `--strict`. The separate `tools/ServiceProbe.wang` is an explicit external service probe, not part of these local verification tests.
