## Why

原 APK 实际运行网页，Windows 安装模板不完整。需要建立可复验的玩家分发路径，不让演示脚本、GPU 探针和正式玩家混淆。

## What Changes

- **BREAKING** Android 不再打包 playground，拒绝非原生回退。
- 新增共享 Wang 参考场景，Windows MSI、Android APK、iOS 工程与 HTML WebGPU 独立产物。
- 为数据更新建立跨平台签名、缓存和失败回退契约。

## Capabilities

### New Capabilities

- `player-distribution`: 原生、Web 玩家、资源更新及发布证据。

## Impact

仅 BlackEngine 工具、宿主、样例和测试。Wang CLI 仍为外部编译器。
