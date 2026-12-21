# wang-cron

English | [简体中文](README-CN.md)

Standard 5-field cron expression parser and matcher for Wang.

## APIs

- `Parse` validates minute/hour/day/month/weekday with `*`, `*/n`, ranges, lists and steps
- `Matches` implements standard cron day-of-month/day-of-week union semantics
- `Valid` returns a boolean parse check
- `CronExpr` exposes parsed field lists and `Error`

## Test

```bash
wang test libraries/wang-cron/tests/Cron.test.wang
wang test --native libraries/wang-cron/tests/Cron.test.wang
```
