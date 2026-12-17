## Why

现有浮点粒子可做表现，但联网、回放需要确定性事件模拟与快照。

## What Changes

- 新增纯 Wang 定点粒子 VfxHelper、回放、同步与独立包。默认 3D 世界空间，Canvas 仅改变绘制。

## Capabilities

### New Capabilities

- `deterministic-vfx`: tick 粒子系统及渲染接口。

### Modified Capabilities

无。

## Impact

独立库与测试，不改变旧版浮点粒子或模拟器。 不依赖新标准库能力。
