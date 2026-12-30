# BlackEngine-FSM

[English](README.md) | **中文**

面向 BlackEngine 的确定性有限状态机。扁平迁移表、优先级排序、守卫表达式、超时迁移、固定容量事件环形队列与状态生命周期监听器。

属于 `BlackEngine-*` 游戏引擎专属库家族。资源校验依赖 `wang-json`（`WangJson`）。

## 特性

- 扁平迁移表，支持优先级与通配源状态 `*`
- 基于标志位的守卫（`!flag`、多条件守卫）
- `AddTimedTransition` 超时迁移，由 `Update(dt)` 驱动
- `New(queueCapacity)` 预分配事件环形队列，支持 `Enqueue`、`DrainEvents`
- `Send` 立即派发，`CanSend` / `AvailableEvents` 查询
- `Listener` 接口：`OnStateEnter`、`OnStateExit`、`OnStateTick`
- 通过 `WangJson` 校验 JSON 状态机清单

## 目录结构

```
BlackEngine-FSM/
├── wang.toml
├── src/
│   ├── Lib.wang          # 运行时 API（入口）
│   ├── Resources.wang    # 资源校验（WangJson）
│   └── resources/        # 库默认资源
│       ├── manifest.json
└── tests/
    ├── Fsm.test.wang
    ├── Resources.test.wang
    ├── Fixture.test.wang
    └── resources/        # 仅测试使用的夹具资源
```

## API 概览

- `New(queueCapacity)`、`AddState`、`RemoveState`、`HasState`
- `AddTransition(from, event, to, guard, action, priority)`、`AddTimedTransition(from, to, after, guard, action, priority)`
- `SetFlag`、`GetFlag`、`GuardPass`
- `Start`、`Send`、`Enqueue`、`Update`、`DrainEvents`、`PendingEvents`
- `LogText`

完整签名与类字段见 `src/Lib.wang`。

## 资源说明

`src/resources/manifest.json` 与 `src/resources/default-fsm.json`。测试夹具独立放在 `tests/resources/sample-fsm.json`。

## 构建与测试

```bash
# VM 测试
wang test tests/Fsm.test.wang
wang test tests/Resources.test.wang
wang test tests/Fixture.test.wang

# native 测试
wang test --native tests/Fsm.test.wang
wang test --native tests/Resources.test.wang
wang test --native tests/Fixture.test.wang
```

需要 Wang CLI（`wang`），并会拉取 `https://github.com/neko233-com/wang-json` 依赖（tag `v0.1.0`）。

## 许可证

见 `LICENSE`。

## Wang / BlackEngine 兼容

要求Wang **1.0.11**，声明BlackEngine **>=0.5.0**；v3锁定WangJson公开提交 `773cb30ac82968053c8108b3193bffce6f522b84`。原3测试文件实际官方Mac ARM64 CWANG=0严格所有权零诊断，Source VM/WBC各 **6/6**；同一源码独立Linux x64 native **6/6**（[run52809193871](https://github.com/neko233-com/BlackEngine/actions/runs/52809193871)）。不可变[组件源码发布v0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/blackengine-fsm-v0.1.0)等于ec915892，实际6子目录安装使用同树共享标签 `mono-gameplay-v0.1.0`，严格266/10零诊断且Source集成marker通过（[run52812762406](https://github.com/neko233-com/BlackEngine/actions/runs/52812762406)）。消费者用非保留PascalCase别名（GameTimer而非Timer）。仅此单仓模块源码/共享安装图验证，不声称每个组件标签重复安装、完整引擎或其他平台。
