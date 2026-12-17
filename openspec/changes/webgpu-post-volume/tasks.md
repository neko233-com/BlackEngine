## Implementation
- [x] 1.1 Share WGSL and resource management
- [x] 1.2 Integrate browsers and both mini-game targets
- [x] 1.3 Validate export, negative cases, resize and hardware pixels
- [x] 1.4 Record verified scope separately from device testing

## Local evidence
- Browser: 6 builds, 18 captures; 2,606,112 graded pixels, max RGB error 1/255. See build/web/post-d714cbe9bc4a4bb5bc039e7ebf00bc48/proof-MLSaa3/report.json. Code-only G1 accepted, double movement with unchanged transition frame: build/web/post-test-dc2f30218203/proof-NseiIq/report.json.
- Mini-games: 4 exports, 18 rejections, PNG and binary atlas parity; 2,792,855 graded picture pixels, max RGB error 1/255. See build/mini-games/3b8882950cca4bd69251aee60bad3034/post-gpu.json. Simulated platform services with real Edge WebGPU; no device claim.
