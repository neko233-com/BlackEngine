## Why
Single screenshot tests and small scenes cannot show the cost of running real game logic, GPU submission, tail latency, or retained memory. Capture the actual two official games under sustained input and make regressions auditable.
## What Changes
Profile and optimize shared Wang frame hot paths and platform loops, use device and compiler-specific evidence and define explicit acceptance checks. No automatic quality reductions.
## Capabilities
### New Capabilities
- `runtime-frame-budget`: reproducible, bounded game workload and performance reports.
## Impact
Development tests, Windows x64, Android and Web players, docs. iOS measurements require Apple hardware. Compiler experiment tracked separately in Wang.
