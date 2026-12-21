# BlackEngine-SceneFlow

[English](README.md) | **中文**

BlackEngine 场景流运行时：场景栈、`Goto` 替换、`Push` 叠加、`Pop` 弹出、out/load/in 定时阶段、忙碌态拒绝、延迟提交、事件与 JSON 配置。

属于 `BlackEngine-*` 游戏引擎专属库家族。JSON 解析与资源校验依赖 `wang-json`（`wjson`）。

## 特性

- 场景定义：`LoadMs`、`OutMs`、`InMs`（`AddScene`）
- `Goto(sceneId, params)` 经 out -> load -> in 阶段后替换场景栈
- `Push(sceneId, params)` 叠加场景；`Pop()` 弹出顶层（根场景不可弹出）
- `Update(dtMs)` 推进阶段，单次调用可跨越零时长阶段，栈变化时返回 `true`
- 忙碌时转换被拒绝并置 `LastError="busy"`；`DrainEvents` 输出 `enter:`、`exit:`、`resume:` 及 pending 事件
- `LoadConfig` 支持可选 `initial` 场景；默认资源位于 `src/resources/`，测试夹具位于 `tests/resources/`

## 目录结构

```
BlackEngine-SceneFlow/
├── wang.toml
├── LICENSE
├── README.md
├── README-CN.md
├── src/
│   ├── Lib.wang          # 运行时 API（入口）
│   ├── Resources.wang    # manifest/config 校验（wjson）
│   └── resources/        # 库自带的默认资源
│       ├── manifest.json
│       └── default-scenes.json
└── tests/
    ├── SceneFlow.test.wang
    ├── Resources.test.wang
    ├── Fixture.test.wang
    └── resources/        # 仅测试用夹具（不随默认资源发布）
        └── sample-scenes.json
```

## API 概览

- `New`, `AddScene`, `FindDef`, `IsBusy`, `PhaseOf`, `Depth`, `Current`, `Params`, `SceneAt`
- `Goto`, `Push`, `Pop`, `Update(flow, dtMs)`
- `DrainEvents`, `LoadConfig(flow, json)`

## 资源与测试

- 默认资源：`src/resources/manifest.json`、`src/resources/default-scenes.json`；测试夹具：`tests/resources/sample-scenes.json`
- 测试：`SceneFlow.test.wang`（2）、`Resources.test.wang`（1）、`Fixture.test.wang`（1）
- 在库根目录执行：

```bash
wang test tests/SceneFlow.test.wang
wang test --native tests/SceneFlow.test.wang
```

## 许可证

见 `LICENSE`。
