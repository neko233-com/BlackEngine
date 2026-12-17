## Why

游戏 UI 原有 5×7 ASCII 字体不能显示中文或离线烘焙的中西文混排字形。

## What Changes

- 新增 Wang BEF1 读取、排版、测量、回退和覆盖率渲染接口。

## Capabilities

### New Capabilities

- `font-atlas`: 离线位图字体运行时。

### Modified Capabilities

无。

## Impact

独立模块，不覆盖现有 ASCII 接口或隐式替换玩家着色器。
