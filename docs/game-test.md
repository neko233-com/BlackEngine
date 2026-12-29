# Game test framework

Lightweight, deterministic test harness for **game logic** (not the Wang
language itself). Library: `src/tools/game_test.wang`. Reference suite:
`tests/game_test.test.wang`.

It is deliberately small: a suite of named cases, a dispatcher you implement,
assertions that record messages, and an aggregate result. No runner process, no
reflection, no exception control flow.

## Quick start

```wang
import "../src/tools/game_test.wang" as gt;

class MyDispatcher implements gt.CaseDispatcher {
    fn dispatch(name: string, ctx: gt.CaseCtx) -> void {
        if name == "player_starts_alive" {
            const p = spawn_player();
            gt.assert_true(ctx, p.hp > 0, "player hp");
            return;
        }
        if name == "jump_apex" {
            const y = simulate_jump_apex();
            gt.assert_eq_f64(ctx, y, 2.25, 1e-6, "jump apex height");
            return;
        }
        gt.ctx_skip(ctx, "unknown case");
    }
}

fn main() -> void {
    const suite = gt.suite_new();
    gt.suite_add(suite, "player_starts_alive");
    gt.suite_add(suite, "jump_apex");
    const result = gt.suite_run(suite, new MyDispatcher { });
    Io.Println(gt.suite_summary(result));
    if !gt.suite_all_passed(result) {
        Io.Println(gt.suite_failure_report(result));
    }
}
```

## Cases and dispatch

- `suite_new()` creates an empty suite; `suite_add(suite, name)` registers a
  case. Duplicate names are rejected (returns `false`, first registration wins).
- `suite_find` / `suite_count` inspect registration.
- `CaseDispatcher` has one method, `dispatch(name, ctx)`. Wang has no function
  pointers, so a case body cannot be stored in the suite. You implement the
  interface and dispatch on the name with an explicit `if` chain - the same
  pattern as `ToolExecutor` in `src/tools/mcp_registry.wang`.
- `suite_run(suite, dispatcher)` runs every registered case in registration
  order and returns a `SuiteResult`. `suite_run_case(dispatcher, name)` runs a
  single case.

## Context and assertions

`CaseCtx` is an interface: `fail(msg)`, `skip(reason)`, `failed()`.
`ctx_new(name)` returns the concrete `CaseState` when you drive a case by hand.

All assertions return `bool` so a case can early-return:

| Assertion | Checks |
|---|---|
| `assert_true(ctx, cond, msg)` | `cond` is true |
| `assert_eq_i64(ctx, actual, expected, msg)` | exact integer equality |
| `assert_eq_f64(ctx, actual, expected, epsilon, msg)` | `abs(actual - expected) <= epsilon` |
| `assert_close_vec3(ctx, actual, expected, epsilon, msg)` | all three components within `epsilon` |
| `assert_frame_hash(ctx, scene, frame, expected, actual)` | deterministic frame-hash regression |

A failing assertion appends a message (with expected/actual, diff, epsilon, or
the actual hash) and returns `false`; it never aborts the case.

## Frame-hash regression

Rendering and hashing stay in the caller (`image.frame_hash` for images, or a
game-level scene hash). The helper only compares and reports:

```wang
const img = render_frame(scene, frame_index);
const actual = image.frame_hash(img);
gt.assert_frame_hash(ctx, "level_1", frame_index, 4096, actual);
```

On mismatch the message contains `scene=<name> frame=<n> expected=<hash>
actual=<hash>`, so a baseline update is a one-line copy of the actual value.

## Results

`SuiteResult` has `total`, `passed`, `failed`, `skipped`, `duration_ms` and
`cases`. Each `CaseResult` has `name`, `passed`, `skipped`, `messages` and
`duration_ms`.

- `result_find(result, name)` returns the case index or `-1`.
- `result_status(case)` returns `"pass"`, `"fail"` or `"skip"`.
- `suite_all_passed(result)` is true when nothing failed.
- `suite_summary(result)` is a one-line counter; `suite_failure_report(result)`
  is a multi-line report of failing cases only.

Durations use the built-in `stopwatch` package. No clock or random source is
read for test decisions.

## Boundaries

- **No function pointers.** Cases are names; the dispatcher's `if` chain is the
  only body lookup. Adding a case means editing the chain.
- **No reflection / auto-discovery.** `@Test` functions are handled by the Wang
  test runner; this harness does not scan for annotated game functions. Every
  case is registered explicitly.
- **No exceptions for assertions.** Failures are data in the context; the suite
  aggregates after the case returns. An actual runtime error in game code still
  propagates normally.
- **Skip does not hide failure.** If a case both skips and has a failing
  assertion, it is reported as `fail`.
- **No built-in rendering.** Frame-hash checks take an already computed hash;
  the harness never owns a graphics device.
