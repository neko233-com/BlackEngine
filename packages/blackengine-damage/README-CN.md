# BlackEngine-Damage

[English](README.md) | **中文**

BlackEngine 伤害计算：物理、魔法与真实伤害；暴击缩放；防御与抗性减伤；百分比与固定格挡；可配置规则与 JSON 配置。

属于 `BlackEngine-*` 游戏引擎专属库家族。JSON 解析与资源校验依赖 `wang-json`（`WangJson`）。

## 特性

- 伤害管线：暴击加成 → 类型减伤 → 格挡 → 最终值下限为 0
- 类型：`physical` 使用 `afterCrit * DefenseScale / (DefenseScale + Defense)` 减伤；`magical` 使用 `afterCrit * (100 - ResistPercent) / 100`；`true` 无视防御、抗性与格挡
- 暴击：`Critical` 为 true 时 `CritBonus = Raw * CritPercent / 100`，`AfterCrit = Raw + CritBonus`；支持负 `CritPercent`（−100..）削弱暴击
- 格挡（仅物理/魔法）：`Blocked = min(AfterMitigation, AfterMitigation * BlockPercent / 100 + BlockFlat)`
- `Calculate(box, Request) -> Result { Kind, Raw, Critical, CritBonus, AfterCrit, AfterMitigation, Mitigated, Blocked, Final }`，并提供 `Quick(...)` 便捷入口
- 规则：`DefenseScale`（>0）、`MaxResistPercent`（0..100）、`MaxCritPercent`（>=0）、`MaxBlockPercent`（0..100）；请求校验错误 `bad_raw`、`bad_kind`、`bad_crit`、`bad_defense`、`bad_resist`、`bad_block`；`LoadConfig` 错误 `invalid_json`、`not_object`、`missing_rules`、`bad_defense_scale`、`bad_max_resist`、`bad_max_crit`、`bad_max_block`

## 目录结构

```
BlackEngine-Damage/
├── wang.toml
├── LICENSE
├── README.md
├── README-CN.md
├── src/
│   ├── Lib.wang          # 运行时 API（入口）
│   ├── Resources.wang    # manifest/config 校验（WangJson）
│   └── resources/        # 库自带的默认资源
│       ├── manifest.json
│       └── default-rules.json
└── tests/
    ├── Damage.test.wang
    ├── Resources.test.wang
    ├── Fixture.test.wang
    └── resources/        # 仅测试用夹具（不随默认资源发布）
        └── sample-damage.json
```

## API 概览

- `New`、`Calculate`、`Quick`、`LoadConfig(box, json)`
- `类：`Rules`、`Request`、`Result`、`Box`

## 资源与测试

- 默认资源：`src/resources/manifest.json`、`src/resources/default-rules.json`；测试夹具：`tests/resources/sample-damage.json`
- 测试：`Damage.test.wang`（3）、`Resources.test.wang`（1）、`Fixture.test.wang`（1）
- 全部测试在 VM 与 native 模式均通过（`wang test` / `wang test --native`）
- 在库根目录执行：

```bash
wang test tests/Damage.test.wang
wang test --native tests/Damage.test.wang
```

## 许可证

见 `LICENSE`。

## Wang / BlackEngine 兼容

要求Wang **1.0.11**，声明BlackEngine **>=0.5.0**；v3锁定WangJson公开提交 `773cb30ac82968053c8108b3193bffce6f522b84`。原3测试文件实际官方Mac ARM64 CWANG=0严格所有权零诊断，Source VM/WBC各 **5/5**；同一源码独立Linux x64 native **5/5**（[run52809193871](https://github.com/neko233-com/BlackEngine/actions/runs/52809193871)）。不可变[组件源码发布v0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/blackengine-damage-v0.1.0)等于ec915892，实际6子目录安装使用同树共享标签 `mono-gameplay-v0.1.0`，严格266/10零诊断且Source集成marker通过（[run52812762406](https://github.com/neko233-com/BlackEngine/actions/runs/52812762406)）。消费者用非保留PascalCase别名（GameTimer而非Timer）。仅此单仓模块源码/共享安装图验证，不声称每个组件标签重复安装、完整引擎或其他平台。
