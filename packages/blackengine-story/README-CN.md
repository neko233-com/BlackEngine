# BlackEngine-Story

[English](README.md) | **中文**

BlackEngine 剧情脚本运行时，兼容 Story233 风格 Markdown DSL：H1 标题、全局配置、带 `id` 的 `##` 节点、元数据字段、说话人/正文、带条件与记录 ID 的选项、命令参数，以及 dialog/choice/end/delay/background/video 运行节点。

属于 `BlackEngine-*` 游戏引擎专属库家族。资源校验依赖 `wang-json`（`WangJson`）。

## 特性

- `Parse(markdown) -> Story`，收集解析错误（如 `bad_option`）
- 节点类型 `dialog`、`choice`、`end`、`delay`、`background`、`video`
- Markdown 字段 `nextId`、`nextStoryId`、`condition`、`comment`，全局配置用 `ConfigOf` 读取
- 选项语法 `- 文本 -> 目标 [| 条件] [| 记录ID]`
- 命令语法 `- type: key=value, ...`，通过 `FindCommand`、`CommandParam` 读取
- `Runner` 运行时：`Start`、`StartStory`、`Advance`、`Choose`、`Update`、`VisibleChoices`、`EvalCondition`、`DrainCommands`、`DrainEvents`
- 条件：`hasItem:<id>`、变量比较（`trust>=5`、`==`、`!=`、`<`、`<=`、`>`）
- `Listener`：`OnNodeEnter`、`OnStoryCommand`、`OnStoryChoice`、`OnStoryEnd`

## 目录结构

```
BlackEngine-Story/
├── wang.toml
├── src/
│   ├── Lib.wang          # 运行时 API（入口）
│   ├── Resources.wang    # 资源校验（WangJson）
│   └── resources/        # 库默认资源
│       ├── manifest.json
└── tests/
    ├── Story.test.wang
    ├── Resources.test.wang
    ├── Fixture.test.wang
    └── resources/        # 仅测试使用的夹具资源
```

## API 概览

- `Parse`、`NodeById`、`ConfigOf`、`FindCommand`、`CommandParam`、`ParseFloat`
- `NewRunner`、`AddListener`、`SetVar`、`GetVar`、`EvalCondition`、`VisibleChoices`
- `Start`、`StartStory`、`Advance`、`Choose`、`Update`、`HasRecord`、`DrainCommands`、`DrainEvents`

完整签名与类字段见 `src/Lib.wang`。

## 资源说明

`src/resources/manifest.json` 与 `src/resources/default-story.md`。测试夹具独立放在 `tests/resources/sample-story.md`。

## 构建与测试

```bash
# VM 测试
wang test tests/Story.test.wang
wang test tests/Resources.test.wang
wang test tests/Fixture.test.wang

# native 测试
wang test --native tests/Story.test.wang
wang test --native tests/Resources.test.wang
wang test --native tests/Fixture.test.wang
```

需要 Wang CLI（`wang`），并会拉取 `https://github.com/neko233-com/wang-json` 依赖（tag `v0.1.0`）。

## 许可证

见 `LICENSE`。

## 本次源码验证范围

Wang1.0.11 Mac ARM64 CWANG=0 所有权严格检查零诊断（45 函数/1 模块），原有 6 个用例分别在 Source/WBC/native 三种模式全部通过，保留资源 JSON、字符串与断言。`WangJson` 采用实际 v3 锁定分支 `773cb30ac82968053c8108b3193bffce6f522b84`，离线锁不变。四库聚合源码凭据 `3c5e0a00ffe160fcf6c6291fcb4de42d76f2d0675d1ac37d9d8914be4809f484`。独立安装依赖图待验证，不代表 GUI/渲染器/Full。
