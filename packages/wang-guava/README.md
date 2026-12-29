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
| Strings | `is_blank`, `default_if_blank`, `repeat`, `pad_start`, `pad_end`, `truncate`, `capitalize`, `camel_to_snake`, `snake_to_camel`, `join_non_empty` |
| Collections | `distinct`, `count_occurrences` |
| Preconditions | `check_arg`, `check_state` |
| Timing | `Stopwatch`, `start_stopwatch` |
| Rate limiting | `RateLimiter`, `new_rate_limiter`, `new_rate_limiter_at` |

`RateLimiter.try_acquire_at(now_ms, permits)` accepts an explicit clock so game
loops and tests are deterministic. `try_acquire(permits)` uses `time.now_ms()`.

## Use

```toml
[dependencies]
guava = { git = "https://github.com/neko233-com/wang-guava", tag = "v0.1.0" }
```

```wang
import guava;

fn main() {
    io.println(guava.camel_to_snake("playerHp"));   // player_hp
    io.println(guava.pad_start("7", 3, "0"));       // 007

    const limiter = guava.new_rate_limiter(10.0, 5);
    if limiter.try_acquire(1) {
        io.println("allowed");
    }
}
```

## Boundaries

- No reflection-based null handling; Wang has no `null`.
- `camel_to_snake` is a pragmatic ASCII-oriented converter, not a full Unicode
  case-mapping library.
- The rate limiter is in-process. It is not a distributed limiter.

## Test

```powershell
wang test tests/test_guava.wang -j 4
wang run tests/smoke.wang
```
