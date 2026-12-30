# BlackEngine-Camera2D

[English](README.md) | **中文**

BlackEngine 确定性整数像素 2D 相机：死区跟随、平滑、世界边界钳制、缩放过渡、确定性震屏、世界/屏幕坐标转换与 JSON 配置。

属于 `BlackEngine-*` 游戏引擎专属库家族。JSON 解析与资源校验依赖 `wang-json`（`WangJson`）。

## 特性

- Deadzone follow with configurable width/height (`SetDeadzone`)
- Frame-rate-independent smoothing (`SmoothMs`; 0 = instant)
- World bounds clamping with automatic centering when bounds are smaller than the viewport
- Integer-percent zoom (`SetZoom`, `ZoomTo`, range 25%..800%)
- Deterministic decaying screen shake (`Shake`, `StopShake`, phase-controlled offsets)
- World/screen coordinate conversion using effective view offset
- JSON config loader with validation-friendly error codes
- Default resources under `src/resources/` and test fixtures under `tests/resources/`

## 目录结构

```
BlackEngine-Camera2D/
├── wang.toml
├── LICENSE
├── README.md
├── README-CN.md
├── src/
│   ├── Lib.wang          # 运行时 API（入口）
│   ├── Resources.wang    # manifest/config 校验（WangJson）
│   └── resources/        # 库自带的默认资源
│       ├── manifest.json
│       └── default-*.json / default-*.md
└── tests/
    ├── <Suite>.test.wang
    ├── Resources.test.wang
    ├── Fixture.test.wang
    └── resources/        # 仅测试用夹具（不随默认资源发布）
```

## API 概览

- `New(viewportW, viewportH)`
- `SetPosition`, `SetTarget`, `SetDeadzone`, `SetSmoothMs`, `SetViewport`
- `SetBounds`, `ClearBounds`, `SetZoom`, `ZoomTo`, `Shake`, `StopShake`
- `Update(camera, dtMs)`
- `ViewX`, `ViewY`, `WorldWidth`, `WorldHeight`
- `WorldToScreenX/Y`, `ScreenToWorldX/Y`
- `LoadConfig(camera, json)`

## 资源与测试

- 默认资源：`src/resources/manifest.json`, `src/resources/default-camera.json`; test fixture `tests/resources/sample-camera.json`
- 测试：Camera2D.test.wang (2), Resources.test.wang (1), Fixture.test.wang (1)
- 在库根目录运行：

```bash
wang test tests/<Suite>.test.wang
wang test --native tests/<Suite>.test.wang
```

## 许可

见 `LICENSE`。

## Wang / BlackEngine 兼容

要求Wang **1.0.11**，声明BlackEngine **>=0.5.0**；v3锁定 WangJson 公开提交 `773cb30ac82968053c8108b3193bffce6f522b84`。原3测试文件实际官方Mac ARM64 CWANG=0严格所有权零诊断，Source VM/WBC 各 **4/4**；同一源码独立 Linux x64 native **4/4**（[run52811314612](https://github.com/neko233-com/BlackEngine/actions/runs/52811314612)）。仅此单仓源码范围，不声明完整引擎或其他平台。

不可变[组件源码发布v0.1.1](https://github.com/neko233-com/BlackEngine/releases/tag/blackengine-camera2d-v0.1.1)等于1a5183b6；实际两模块安装图使用同树共享标签 `mono-inventory-camera-v0.1.1`，严格194/6零诊断及Source集成marker通过（[run52813321990](https://github.com/neko233-com/BlackEngine/actions/runs/52813321990)），消费者别名GameInventory、GameCamera2D。未声称每个组件标签分别重复安装。
