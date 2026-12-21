# BlackEngine-Input

[English](README.md) | **中文**

BlackEngine 输入动作系统：上下文栈、多按键动作绑定、改键、输入缓冲、消费、轴辅助、事件日志与 JSON 配置。

属于 `BlackEngine-*` 游戏引擎专属库家族。JSON 解析与资源校验依赖 `wang-json`（`wjson`）。

## 特性

- Context stack (`PushContext`, `PopContext`, `ActiveContexts`): topmost context overrides an action, lower contexts remain as fallback
- Multiple key/button codes per action (`Bind`, `Unbind`, `Rebind`, `BoundCode`)
- Per-frame raw input feed (`Press`, `Release`, `Update(dtMs)`)
- Buffered presses (`WasPressed`, `BufferWindowMs`, `Consume`) survive short frame gaps
- Queries `IsDown`, `WasReleased`, 1D `Axis`; event log (`DrainEvents`)
- JSON config loader for contexts, bindings and initial stack
- Default resources under `src/resources/` and test fixtures under `tests/resources/`

## 目录结构

```
BlackEngine-Input/
├── wang.toml
├── LICENSE
├── README.md
├── README-CN.md
├── src/
│   ├── Lib.wang          # 运行时 API（入口）
│   ├── Resources.wang    # manifest/config 校验（wjson）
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

- `New(bufferWindowMs)`
- `PushContext`, `PopContext`, `ActiveContexts`
- `Bind`, `Unbind`, `Rebind`, `BoundCode`
- `Press`, `Release`, `Update(dtMs)`
- `IsDown`, `WasPressed`, `WasReleased`, `Consume`, `Axis`
- `DrainEvents`, `LoadConfig(input, json)`

## 资源与测试

- 默认资源：`src/resources/manifest.json`, `src/resources/default-input.json`; test fixture `tests/resources/sample-input.json`
- 测试：Input.test.wang (2), Resources.test.wang (1), Fixture.test.wang (1)
- 在库根目录运行：

```bash
wang test tests/<Suite>.test.wang
wang test --native tests/<Suite>.test.wang
```

## 许可

见 `LICENSE`。
