## 1. Implementation and verification
- [x] 1.1 Opt-in animation package: both interpreter and native tests resolve the same implementation and yield moving region transforms.
- [x] 1.2 Document reproducible local evidence and unverified scope.

## 验证（2026-12-12，Windows x64）

复跑 docs/spine43.md 中的 release CLI 命令：引擎 tests/spine43.test.wang 解释器与 native 各 7/7，独立 BlackEngine-demo-25D/tests/rig.test.wang 各 1/1。原创骨架 8 根骨骼，walk 采样 0 与 0.3 秒的矩阵分量异号。非官方运行时兼容认证。
