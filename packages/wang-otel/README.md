# wang-otel

English | [简体中文](README-CN.md)

Minimal OTEL-style counter/gauge/histogram and span JSON builders plus resource-scoped export JSON. OTLP/HTTP JSON exporters (`ExportMetrics`, `ExportTraces`, `PostHttp`) use Wang Net plaintext sockets; HTTPS is explicitly rejected. Offline JSON builders unchanged.

- 2026-12-19: expanded API and VM/native tests.
