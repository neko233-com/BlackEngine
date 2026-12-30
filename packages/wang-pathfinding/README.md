# wang-pathfinding

English | [简体中文](README-CN.md)

Grid A* pathfinding with Manhattan heuristic and blocked-cell support.

## APIs

- `Grid` construction with blocked cell set
- `FindPath` 4-neighbour A* returning shortest path cost and cells
- Deterministic tie-breaking for simulation

## Test

```bash
wang check . --ownership
wang test --strict tests/Pathfinding.test.wang
wang test --strict --wbc tests/Pathfinding.test.wang
wang test --strict --native tests/Pathfinding.test.wang
```

Canonical entry: `src/Lib.wang`. Module alias: `Pathfinding`. Wang 1.0.11 and BlackEngine >=0.5.0 are explicit package requirements.

Current independent synthetic qualification: official Wang 1.0.11 Linux x64 (scoped experimental), CWANG=0. Source commit `0531708d406f8cc05a6fc1bc2098371fce5cb783`, tree `9e21ca9f80217bde3049508612bdfe7d70b61231`; [run 52766028379](https://github.com/neko233-com/BlackEngine/actions/runs/52766028379), exact evidence archive 16,979 bytes, SHA256 `7506539fc63070ff3af65e47f9c1f32e9d9ccf2b0efd36549cb1b4a0df104d36`. Strict ownership 0 diagnostics, all 2/2 Source, WBC and native, no failures/unsupported. No whole-root integration or other target claim.
