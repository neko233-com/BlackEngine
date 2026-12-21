## 1. Standalone SDK

- [x] 1.1 Add an independent Wang package and desktop bindings.
- [x] 1.2 Guard initialization, expected App ID, callbacks and shutdown.
- [x] 1.3 Document host setup and consumer API.

## 2. Verification

- [x] 2.1 Exercise the injected lifecycle in VM, native tests and an AOT executable.
- [x] 2.2 Check desktop adapter compilation and a missing-library failure.
- [x] 2.3 Validate this change with OpenSpec strict mode.
- [ ] 2.4 Verify live Steam sessions on macOS, Linux and Windows with licensed local redistributables.

## Evidence

- macOS, Wang 1.0.0, sibling BlackEngine-SDK-Steam on local main. Reproduction commands in its README.
- Strict VM and native tests each passed 6/6. The independent AOT contract executable passed all six scenarios. Five scenarios use a recording driver. One checks invalid input with the desktop adapter.
- The independent path dependency in examples/Probe passed ownership checking and native compilation. VM and AOT loading both stopped at missing libsteam_api.dylib with exit code 1, as expected. No successful Steam connection or non-macOS host execution was verified.
