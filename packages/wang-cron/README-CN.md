# wang-cron

[English](README.md) | 简体中文

Wang 的标准 5 字段 cron 表达式解析与匹配库。

## API

- `Parse` 校验分/时/日/月/周，支持 `*`、`*/n`、范围、列表和步长
- `Matches` 实现标准 cron 的日/星期并集匹配语义
- `Valid` 返回解析是否成功的布尔值
- `CronExpr` 暴露解析后的字段列表与 `Error`

## 测试

```bash
wang test libraries/wang-cron/tests/Cron.test.wang
wang test --native libraries/wang-cron/tests/Cron.test.wang
```
