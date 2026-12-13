## 1. Run an editor-only Wang package

- [x] 1.1 Validate and run editor-only Wang entry points
- [x] 1.2 Test using the Editor sample

## 验证（2026-12-12，Windows x64）

将同级 BlackEngine-Editor/examples/Editor 复制到临时测试工程，按 docs/projects.md 调用 tools/editor-tool.ps1。Register 注册 4 项，report 输出检查清单；../report、Bad、absent 均拒绝。重复 ID 注册失败且先前 toolbar.beui 的 SHA-256 不变。该入口执行受信任代码，不提供沙箱。
