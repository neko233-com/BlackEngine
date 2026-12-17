## 1. Trusted framework preview checks
- [x] 1.1 Exercise explicit consent and cancellation, framework edit, refusal, recovery and owned game shutdown.
- [x] 1.2 Verify both GPU templates and project restoration; validate OpenSpec.

Run `pwsh -NoProfile -File tests/framework_code_live.ps1` on Windows x64 (add `-Baseline` for plain gameplay). The native probe sends messages only to its private Editor HWND. Read each template's summary.json and recovery.png under the printed evidence directory. The frames show the Editor Console, not a player readback. The real game runs separately as a child of the active job.
