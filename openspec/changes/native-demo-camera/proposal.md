## Why
模板的 3D 离线回放无法验证转向、遮挡恢复和实际窗口中的 HUD 布局。Mac 开发需要可交互的玩家入口。

## What Changes
在现有 ChronoArena 宿主增加 Demo3D 模式和独立原生回放探针。通过相机模块的闭线段测试选择需要降下的围墙，按画布参考尺寸布局。

## Capabilities
### New Capabilities
- `native-demo-camera` 提供原生近墙锁定、旋转和 HUD 回读。

## Impact
改动位于 src/camera、src/ui、examples/ChronoArena 与接口文档。保留模板引脚、默认战斗和旧离线取景。
