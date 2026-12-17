## 1. Implementation
- [x] 1.1 Correlate delayed timings and add replay controls
- [x] 1.2 Verify replay transitions, GPU reporting and normal Play recovery


## Evidence
415 interpreter and 415 native tests. 1920x1080 WGL 2D and D3D12 3D: real RGB prefix comparison, GPU IDs, paused Esc, stale rejection, replay exit. See build/perf-ui-919b69cde4334a82a8f4711c71fa9d20.
