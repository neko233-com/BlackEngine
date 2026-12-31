# wang-behaviortree

English | [简体中文](README-CN.md)

Behavior tree runtime with blackboard.

## APIs

- Nodes: `Sequence`, `Selector`, `Inverter`, `Condition`, `SetValue`, `IncValue`, `Wait`, `Success`, `Failure`
- `Tick` returns `success`/`failure`/`running`; `running` resumes from saved child index
- `Reset` clears running state

## Test

```bash
wang check . --ownership
wang test --strict tests/BehaviorTree.test.wang
wang test --strict --wbc tests/BehaviorTree.test.wang
wang test --strict --native tests/BehaviorTree.test.wang
```

Canonical entry: `src/Lib.wang`. Module alias: `BehaviorTree`. Wang 1.0.11 and BlackEngine >=0.5.0 are explicit package requirements.

Current independent synthetic qualification: official Wang 1.0.11 Linux x64 (scoped experimental), CWANG=0. Source commit `0531708d406f8cc05a6fc1bc2098371fce5cb783`, tree `9e21ca9f80217bde3049508612bdfe7d70b61231`; [run 52766028379](https://github.com/neko233-com/BlackEngine/actions/runs/52766028379), exact evidence archive 16,979 bytes, SHA256 `7506539fc63070ff3af65e47f9c1f32e9d9ccf2b0efd36549cb1b4a0df104d36`. Strict ownership 0 diagnostics, all 2/2 Source, WBC and native, no failures/unsupported. No whole-root integration or other target claim.

## Current independent named source / 当前独立命名源码

Prior exact official Wang1.0.11 CWANG=0 Linux x64 2×3 original BehaviorTree cases, prior strict20/2 passed, same current non-doc source/test/sidecar bytes verified. New combined distinct `GameBehaviorTree`, `GamePathfinding`, `GameActionTiming` branch-installed representative Source marker and strict38/4 zero diagnostics actual [run52876822438](https://github.com/neko233-com/BlackEngine/actions/runs/52876822438), generated exact v3 lock `8fbd9cec3bc626accc08a67fac5635d1f4e5596af7994c6750da4061bd524350`, one same-origin source generation. [behavior-tree-v0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/behavior-tree-v0.1.0) freezes the same immutable mono source `a43cce18c4b281f6a95aaf1a634444a19162aeec`; no separate tagged runtime or prior cases repeat, no standalone repository change. No whole ChronoArena, broad gameplay, physics/AI behavior, rendering, device or Full qualification.
