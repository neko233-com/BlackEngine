## Implementation
- [x] 1.1 Preflight and bounded CLI diagnostic handling
- [x] 1.2 Offline tests and local-only preflight
- [ ] 1.3 Confirm authorized AppID with official IDE and device

## Evidence
17 CLI status cases and five preflight refusals passed. The installed CLI reported a logged-in session but rejected a local-only export (AppID code 10 despite exit zero). The same 11-file package passed PNG and raw atlas WebGPU readback on NVIDIA hardware under a simulated host, not in the official IDE. No upload.
