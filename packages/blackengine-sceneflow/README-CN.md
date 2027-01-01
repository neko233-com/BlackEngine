# BlackEngine-SceneFlow

[English](README.md) | **中文**

BlackEngine 场景流运行时：场景栈、`Goto` 替换、`Push` 叠加、`Pop` 弹出、out/load/in 定时阶段、忙碌态拒绝、延迟提交、事件与 JSON 配置。

属于 `BlackEngine-*` 游戏引擎专属库家族。JSON 解析与资源校验依赖 `wang-json`（`WangJson`）。

## 特性

- 场景定义：`LoadMs`、`OutMs`、`InMs`（`AddScene`）
- `Goto(sceneId, params)` 经 out -> load -> in 阶段后替换场景栈
- `Push(sceneId, params)` 叠加场景；`Pop()` 弹出顶层（根场景不可弹出）
- `Update(dtMs)` 推进阶段，单次调用可跨越零时长阶段，栈变化时返回 `true`
- 忙碌时转换被拒绝并置 `LastError="busy"`；`DrainEvents` 输出 `enter:`、`exit:`、`resume:` 及 pending 事件
- `LoadConfig` 先完整校验场景定义及必要的初始转换，通过后才追加；默认资源位于 `src/resources/`，测试夹具位于 `tests/resources/`

## 目录结构

```
BlackEngine-SceneFlow/
├── wang.toml
├── LICENSE
├── README.md
├── README-CN.md
├── src/
│   ├── Lib.wang          # 运行时 API（入口）
│   ├── Resources.wang    # manifest/config 校验（WangJson）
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
- 测试：`SceneFlow.test.wang`（3）、`Resources.test.wang`（1）、`Fixture.test.wang`（1）
- 在库根目录执行：

```bash
wang test tests/SceneFlow.test.wang
wang test --native tests/SceneFlow.test.wang
```

## 许可证

见 `LICENSE`。

## Wang / BlackEngine 兼容

要求Wang **1.0.11**，声明BlackEngine **>=0.5.0**；v3锁定WangJson公开提交 `773cb30ac82968053c8108b3193bffce6f522b84`。实际官方Mac ARM64 CWANG=0严格零（142/4函数/模块），原3测试文件Source VM/WBC/native各 **4/4**。仅此单仓源码范围，独立安装已验证：[共享源码标签 mono-save-scene-v0.1.0](https://github.com/neko233-com/BlackEngine/tree/mono-save-scene-v0.1.0) 精确82d85f88e62c44dadf2cd120d7e67ab40169a1e9，官方 Linux x64 CWANG=0 严格166/6零诊断，SaveSystem/SceneFlow联合Source代表性用例及v3锁/七项原始记录验证通过（[运行52819073782](https://github.com/neko233-com/BlackEngine/actions/runs/52819073782)）；[独立组件发布](https://github.com/neko233-com/BlackEngine/releases/tag/blackengine-sceneflow-v0.1.0)，不声称完整引擎或其他平台。

主分支维护：后续场景定义非法、初始场景不存在或初始转换忙碌时，不修改场景目录、栈及事件；成功时保持原有追加顺序和转换行为。官方 Mac ARM64 Wang1.0.11 CWANG=0 严格所有权检查通过（143 函数/4 模块/27 结构体），受影响 SceneFlow（3）与示例 Fixture（1）在 Source/WBC/native 各 4/4（12 次执行）。未重复运行 Resources、独立安装及其他平台验证。
