# wang-guava

English | [简体中文](README-CN.md)

Guava-style small utilities for Wang: strings, preconditions, collections, a
stopwatch, and a deterministic token-bucket rate limiter.

Independent library. Consume it with a Git tag or a local path.

## Status

`implemented` for the surface below. Pure Wang, so the interpreter and native
AOT share behavior. No host bindings, no hidden global state.

| Area | API |
|---|---|
| Strings | `IsBlank`, `DefaultIfBlank`, `Repeat`, `PadStart`, `PadEnd`, `Truncate`, `Capitalize`, `CamelToSnake`, `SnakeToCamel`, `JoinNonEmpty` |
| Collections | `Distinct`, `CountOccurrences` |
| Preconditions | `CheckArg`, `CheckState` |
| Timing | `Stopwatch`, `StartStopwatch` |
| Rate limiting | `RateLimiter`, `NewRateLimiter`, `NewRateLimiterAt` |

`RateLimiter.TryAcquireAt(now_ms, permits)` accepts an explicit clock so game
loops and tests are deterministic. `TryAcquire(permits)` uses `Time.NowMs()`.

## Use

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

## Boundaries

- No reflection-based null handling; Wang has no `null`.
- `CamelToSnake` is a pragmatic ASCII-oriented converter, not a full Unicode
  case-mapping library.
- The rate limiter is in-process. It is not a distributed limiter.

## Test

```powershell
wang test tests/test_guava.wang -j 4
wang run tests/smoke.wang
```
