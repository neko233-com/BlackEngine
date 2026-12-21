# BlackEngine-i18n

[English](README.md) | **中文**

BlackEngine 国际化运行时：语言表、带防环的 fallback 链、当前语言切换、Key 查询与覆盖、`{name}` 占位符格式化、缺失 Key 事件与 JSON 配置。

属于 `BlackEngine-*` 游戏引擎专属库家族。JSON 解析与资源校验依赖 `wang-json`（`wjson`）。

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
│   ├── Resources.wang    # manifest/config 校验（wjson）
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
