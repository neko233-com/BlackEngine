# BlackEngine-Stat

[English](README.md) | **中文**

BlackEngine 属性运行时：带上下界的属性定义、基值按上下界裁剪、可追踪来源的固定/百分比修正层、单个移除/按来源移除/清空、最终值裁剪、事件与 JSON 配置。

属于 `BlackEngine-*` 游戏引擎专属库家族。JSON 解析与资源校验依赖 `wang-json`（`WangJson`）。

## 特性

- 属性定义字段 `Id`、`Name`、`DefaultValue`、`MinValue`、`MaxValue`；`AddDef` 拒绝空 id、非法上下界、默认值越界与重复定义（`bad_stat_def`、`duplicate_stat`）
- 基值通过 `SetBase` 设置（按定义上下界裁剪），通过 `BaseValue` 读取
- 修正通过 `AddModifier(stat, kind, value, source)` 添加，`kind` 为 `flat` 或 `percent`，支持负值
- `RemoveModifier(id)`、`RemoveBySource(source)`、`ClearStatModifiers(stat)`、`ModifierCount(stat)`
- `SummaryOf(stat)` 返回 `Summary { Base, Flat, Percent, Value }`，其中 `Value = clamp((Base + Flat) * (100 + Percent) / 100, Min, Max)`；`Effective(stat)` 返回裁剪后的生效值
- `DrainEvents` 与 `LoadConfig`（`stats[]`，可选初始 `modifiers[]`）；错误通过 `LastError` 返回（`invalid_json`、`not_object`、`missing_stats`、`bad_stat_def`、`duplicate_stat`、`unknown_stat`、`bad_kind`、`unknown_modifier`）

## 目录结构

```
BlackEngine-Stat/
├── wang.toml
├── LICENSE
├── README.md
├── README-CN.md
├── src/
│   ├── Lib.wang          # 运行时 API（入口）
│   ├── Resources.wang    # manifest/config 校验（WangJson）
│   └── resources/        # 库自带的默认资源
│       ├── manifest.json
│       └── default-stats.json
└── tests/
    ├── Stat.test.wang
    ├── Resources.test.wang
    ├── Fixture.test.wang
    └── resources/        # 仅测试用夹具（不随默认资源发布）
        └── sample-stats.json
```

## API 概览

- `New`、`AddDef`、`FindDef`、`SetBase`、`BaseValue`
- `AddModifier`、`RemoveModifier`、`RemoveBySource`、`ClearStatModifiers`、`ModifierCount`
- `SummaryOf`、`Effective`、`DrainEvents`、`LoadConfig(box, json)`

## 资源与测试

- 默认资源：`src/resources/manifest.json`、`src/resources/default-stats.json`；测试夹具：`tests/resources/sample-stats.json`
- 测试：`Stat.test.wang`（3）、`Resources.test.wang`（1）、`Fixture.test.wang`（1）
- 全部测试在 VM 与 native 模式均通过（`wang test` / `wang test --native`）
- 在库根目录执行：

```bash
wang test tests/Stat.test.wang
wang test --native tests/Stat.test.wang
```

## 许可证

见 `LICENSE`。

## Wang / BlackEngine 兼容

要求Wang **1.0.11**，声明BlackEngine **>=0.5.0**；v3锁定WangJson公开提交 `773cb30ac82968053c8108b3193bffce6f522b84`。原3测试文件实际官方Mac ARM64 CWANG=0严格所有权零诊断，Source VM/WBC各 **5/5**；同一源码独立Linux x64 native **5/5**（[run52809193871](https://github.com/neko233-com/BlackEngine/actions/runs/52809193871)）。不可变[组件源码发布v0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/blackengine-stat-v0.1.0)等于ec915892，实际6子目录安装使用同树共享标签 `mono-gameplay-v0.1.0`，严格266/10零诊断且Source集成marker通过（[run52812762406](https://github.com/neko233-com/BlackEngine/actions/runs/52812762406)）。消费者用非保留PascalCase别名（GameTimer而非Timer）。仅此单仓模块源码/共享安装图验证，不声称每个组件标签重复安装、完整引擎或其他平台。
