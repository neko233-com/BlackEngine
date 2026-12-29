# Game test framework

Lightweight, deterministic test harness for **game logic** (not the Wang
language itself). Library: `src/tools/GameTest.wang`. Reference suite:
`tests/GameTest.test.wang`.

It is deliberately small: a suite of named cases, a dispatcher you implement,
assertions that record messages, and an aggregate result. No runner process, no
reflection, no exception control flow.

## Quick start

```wang
import "../src/tools/GameTest.wang" as gt;
import "../src/game/Arcade2D.wang" as arcade;
@Version("1")

class MyDispatcher implements gt.CaseDispatcher {
    fn Dispatch(name: string, ctx: gt.CaseCtx) -> void {
        if (name == "player_starts_alive") {
            const p = arcade.New();
            gt.AssertTrue(ctx, p.health > 0, "player hp");
            return;
        }
        if (name == "shot_hits_target") {
            const hit = arcade.Swept(0, 0, 100, 0, 50, 0, 5);
            gt.AssertTrue(ctx, hit, "shot crossed the target");
            return;
        }
        gt.CtxSkip(ctx, "unknown case");
    }
}

fn main() -> void {
    const suite = gt.SuiteNew();
    gt.SuiteAdd(suite, "player_starts_alive");
    gt.SuiteAdd(suite, "shot_hits_target");
    const result = gt.SuiteRun(suite, new MyDispatcher { });
    Io.Println(gt.SuiteSummary(result));
    if (!gt.SuiteAllPassed(result)) {
        Io.Println(gt.SuiteFailureReport(result));
    }
}
```

## Cases and dispatch

- `SuiteNew()` creates an empty suite; `SuiteAdd(suite, name)` registers a
  case. Duplicate names are rejected (returns `false`, first registration wins).
- `SuiteFind` / `SuiteCount` inspect registration.
- `CaseDispatcher` has one method, `Dispatch(name, ctx)`. Wang has no function
  pointers, so a case body cannot be stored in the suite. You implement the
  interface and dispatch on the name with an explicit `if` chain - the same
  pattern as `ToolExecutor` in `src/tools/ToolRegistry.wang`.
- `SuiteRun(suite, dispatcher)` runs every registered case in registration
  order and returns a `SuiteResult`. `SuiteRunCase(dispatcher, name)` runs a
  single case.

## Context and assertions

`CaseCtx` is an interface: `Fail(msg)`, `Skip(reason)`, `Failed()`.
`CtxNew(name)` returns the concrete `CaseState` when you drive a case by hand.

All assertions return `bool` so a case can early-return:

| Assertion | Checks |
|---|---|
| `AssertTrue(ctx, cond, msg)` | `cond` is true |
| `AssertEqI64(ctx, actual, expected, msg)` | exact integer equality |
| `AssertEqF64(ctx, actual, expected, epsilon, msg)` | `abs(actual - expected) <= epsilon` |
| `AssertCloseVec3(ctx, actual, expected, epsilon, msg)` | all three components within `epsilon` |
| `AssertFrameHash(ctx, scene, frame, expected, actual)` | deterministic frame-hash regression |

A failing assertion appends a message (with expected/actual, diff, epsilon, or
the actual hash) and returns `false`; it never aborts the case.

## Frame-hash regression

Rendering and hashing stay in the caller (`image.FrameHash` for images, or a
game-level scene hash). The helper only compares and reports:

```wang
const img = render_frame(scene, frame_index);
const actual = image.FrameHash(img);
gt.AssertFrameHash(ctx, "level_1", frame_index, 4096, actual);
```

On mismatch the message contains `scene=<name> frame=<n> expected=<hash>
actual=<hash>`, so a baseline update is a one-line copy of the actual value.

## Results

`SuiteResult` has `total`, `passed`, `failed`, `skipped`, `duration_ms` and
`cases`. Each `CaseResult` has `name`, `passed`, `skipped`, `messages` and
`duration_ms`.

- `ResultFind(result, name)` returns the case index or `-1`.
- `ResultStatus(case)` returns `"pass"`, `"fail"` or `"skip"`.
- `SuiteAllPassed(result)` is true when nothing failed.
- `SuiteSummary(result)` is a one-line counter; `SuiteFailureReport(result)`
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
