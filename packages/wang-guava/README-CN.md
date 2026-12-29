# wang-guava

[English](README.md) | 简体中文

Guava 风格的小型工具集：字符串、前置条件、集合、秒表，以及确定性的令牌桶限流器。

独立库。可通过 Git tag 或本地路径引入。

## 状态

下表接口均标记为 `implemented`。纯 Wang 实现，解释器与 native AOT 行为一致。无宿主绑定，无隐藏全局状态。

| 领域 | API |
|---|---|
| 字符串 | `IsBlank`, `DefaultIfBlank`, `Repeat`, `PadStart`, `PadEnd`, `Truncate`, `Capitalize`, `CamelToSnake`, `SnakeToCamel`, `JoinNonEmpty` |
| 集合 | `Distinct`, `CountOccurrences` |
| 前置条件 | `CheckArg`, `CheckState` |
| 计时 | `Stopwatch`, `StartStopwatch` |
| 限流 | `RateLimiter`, `NewRateLimiter`, `NewRateLimiterAt` |

`RateLimiter.TryAcquireAt(now_ms, permits)` 接受显式时钟，使游戏循环和测试保持确定性。`TryAcquire(permits)` 使用 `Time.NowMs()`。

## 使用

```toml
[dependencies]
guava = { git = "https://github.com/neko233-com/wang-guava", tag = "v0.1.0" }
```

```wang
import guava;

fn main() {
    Io.Println(guava.CamelToSnake("playerHp"));   // player_hp
    Io.Println(guava.PadStart("7", 3, "0"));       // 007

    const limiter = guava.NewRateLimiter(10.0, 5);
    if (limiter.TryAcquire(1)) {
        Io.Println("allowed");
    }
}
```

## 边界

- 不做反射式空值处理；Wang 没有 `null`。
- `CamelToSnake` 是面向 ASCII 的务实转换器，不是完整的 Unicode 大小写映射库。
- 限流器是进程内的，不是分布式限流器。

## 测试

```powershell
wang test tests/test_guava.wang -j 4
wang run tests/smoke.wang
```
