## 1. Implementation
- [x] 1.1 Collect asynchronous samples and capture successful draws
- [x] 1.2 Verify replay transitions, GPU reporting and normal Play recovery


## Evidence
Windows WGL and D3D12 x Demo2D and Demo3D: 270 frame readbacks; 256/256 delayed samples per transport run, all sourced two frames earlier. Engine tests: 809 interpreter and 809 native. See build/windows/gpu-proof-322abb57d26544cd9ade1b670219612c/summary.json.
