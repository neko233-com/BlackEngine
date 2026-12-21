# wang-otel

[English](README.md) | 简体中文

最小化 OTEL 风格 counter/gauge/histogram 和 span JSON 构造器，以及按 resource 作用域导出的 JSON。OTLP/HTTP JSON 导出器（`ExportMetrics`、`ExportTraces`、`PostHttp`）使用 Wang Net 明文 socket；HTTPS 会被明确拒绝。离线 JSON 构造器保持可用。

- 2026-12-19：扩展 API 与 VM/native 测试。
