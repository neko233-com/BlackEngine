# BlackEngine-Input

[English](README.md) | **中文**

BlackEngine 输入动作系统：上下文栈、多按键动作绑定、改键、输入缓冲、消费、轴辅助、事件日志与 JSON 配置。

属于 `BlackEngine-*` 游戏引擎专属库家族。JSON 解析与资源校验依赖 `wang-json`（`wjson`）。

## 特性

- Context stack (`PushContext`, `PopContext`, `ActiveContexts`): topmost context overrides an action, lower contexts remain as fallback
- Multiple key/button codes per action (`Bind`, `Unbind`, `Rebind`, `BoundCode`)
- Per-frame raw input feed (`Press`, `Release`, `Update(dtMs)`)
- 按键缓冲（`WasPressed`、`BufferWindowMs`、`Consume`）设为 0 时仅按下当帧有效。移除动作的最后一个绑定会清除按住状态和缓冲。
- Queries `IsDown`, `WasReleased`, 1D `Axis`; event log (`DrainEvents`)
- JSON 配置事务加载：`LoadConfig` 返回失败时，除 `LastError` 外，现有绑定、上下文、缓冲、按住状态和事件记录保持不变；成功时按原顺序追加。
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
- 测试：Input.test.wang (5), Resources.test.wang (1), Fixture.test.wang (1)
- 在库根目录运行：

```bash
wang test tests/<Suite>.test.wang
wang test --native tests/<Suite>.test.wang
```

## 许可

见 `LICENSE`。

## Wang / BlackEngine 兼容性

要求Wang **1.0.11**，声明BlackEngine **>=0.5.0**；v3锁定WangJson公开提交 `773cb30ac82968053c8108b3193bffce6f522b84`。实际官方Mac ARM64 CWANG=0严格零（154/4函数/模块），原3测试文件Source VM/WBC/native各 **6/6**。仅此单仓源码范围，独立安装已验证：[共享源码标签 mono-input-v0.1.1](https://github.com/neko233-com/BlackEngine/tree/mono-input-v0.1.1) 精确929181898e2db59fb8043e307b3d01bf6fa482fb，官方Linux x64 CWANG=0严格155/5零诊断、代表性Source用例及v3锁/七项原始记录通过（[运行52822855478](https://github.com/neko233-com/BlackEngine/actions/runs/52822855478)）；[组件发布 blackengine-input-v0.1.1](https://github.com/neko233-com/BlackEngine/releases/tag/blackengine-input-v0.1.1)，不声称完整引擎或其他平台。

主分支维护（2027-01-01）：使用现有精确官方 Wang 1.0.11 Mac ARM64 编译器，CWANG=0，仅重跑受影响的输入和配置用例。严格所有权检查通过（155 函数、4 模块、28 结构体）；Input.test.wang 5/5 与 Fixture.test.wang 1/1 在 Source VM、WBC、Native 各通过（合计 18/18）。新增测试覆盖后段重复绑定及无效上下文拒绝，不污染按住/缓冲状态或事件记录，再验证成功追加。未重跑无关 Resources 用例；上述不可变 0.1.1 发布证据不变，本次未发布新组件标签，未验收安装消费或其他平台。
