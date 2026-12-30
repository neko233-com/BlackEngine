# BlackEngine-i18n

[English](README.md) | **中文**

BlackEngine 国际化运行时：语言表、带防环的 fallback 链、当前语言切换、Key 查询与覆盖、`{name}` 占位符格式化、缺失 Key 事件与 JSON 配置。

属于 `BlackEngine-*` 游戏引擎专属库家族。JSON 解析与资源校验依赖 `wang-json`（`WangJson`）。

## 特性

- `New(active)` / `AddLocale(code, fallback)` / `SetActive` / `ActiveLocale`
- 带防环与缺失追踪的 fallback 链查找
- `AddText` / `HasKey` / `Count` / `Translate` / `TranslateOr`
- `Format(key, argKeys, argValues)` 支持 `{name}` 占位符替换
- `DrainEvents` 缺失 Key 事件与 `LoadConfig` JSON 加载
- 默认资源位于 `src/resources/`，测试夹具位于 `tests/resources/`

## 目录结构

```
BlackEngine-i18n/
├── wang.toml
├── LICENSE
├── README.md
├── README-CN.md
├── src/
│   ├── Lib.wang          # 运行时 API（入口）
│   ├── Resources.wang    # manifest/config 校验（WangJson）
│   └── resources/        # 库自带的默认资源
│       ├── manifest.json
│       └── default-i18n.json
└── tests/
    ├── I18n.test.wang
    ├── Resources.test.wang
    ├── Fixture.test.wang
    └── resources/        # 仅测试用夹具（不随默认资源发布）
        └── sample-i18n.json
```

## API 概览

- `New`, `AddLocale`, `SetActive`, `ActiveLocale`, `FindLocale`
- `AddText`, `HasKey`, `Count`, `Translate`, `TranslateOr`, `Format`
- `DrainEvents`, `LoadConfig(localization, json)`

## 资源与测试

- 默认资源：`src/resources/manifest.json`、`src/resources/default-i18n.json`；测试夹具：`tests/resources/sample-i18n.json`
- 测试：`I18n.test.wang`（2）、`Resources.test.wang`（1）、`Fixture.test.wang`（1）
- 在库根目录执行：

```bash
wang test tests/I18n.test.wang
wang test --native tests/I18n.test.wang
```

## 许可证

见 `LICENSE`。

## 本次源码验证范围

Wang1.0.11 Mac ARM64 CWANG=0 所有权严格检查零诊断（138 函数/4 模块），原有 4 个用例分别在 Source/WBC/native 三种模式全部通过，保留资源 JSON、字符串与断言。`WangJson` 采用实际 v3 锁定分支 `773cb30ac82968053c8108b3193bffce6f522b84`，离线锁不变。四库聚合源码凭据 `3c5e0a00ffe160fcf6c6291fcb4de42d76f2d0675d1ac37d9d8914be4809f484`。独立四库实际依赖图严格检查 266/8 零诊断及 Source API 验证 [run52841444734](https://github.com/neko233-com/BlackEngine/actions/runs/52841444734)，共享标签 mono-narrative-locale-v0.1.0 指向同一源码，锁 `cd68ffa2e87c3e0c0b17ae2ddab3094c21a7b5528c7e2a64f010c27a64347276`，凭据 `8d230cc4f884eeabc5935b497b054c0e1ce638ee9c2913ede70f451cea344cd8`。[I18n0.1.0 独立源码发行](https://github.com/neko233-com/BlackEngine/releases/tag/blackengine-i18n-v0.1.0)；共享源码安装验证，不声称逐组件标签重复运行或 GUI/渲染器/Full。
