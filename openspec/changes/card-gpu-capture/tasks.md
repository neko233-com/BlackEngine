## 1. Offscreen pass

- [x] 1.1 Implement Begin and End with state restoration.
- [x] 1.2 Validate pixel detail and orientation at 720 by 1280 and 2160 by 3840.
- [x] 1.3 Verify return to the live window after capture.
- [x] 1.4 Run a 60-frame HD sequence with a single output file, checking the last frame. Apple M4 measured 11.53 seconds. Sampled process working set increased from 267.0 to 270.3 MiB, so long-term memory stability remains unverified. Reproduction commands are in examples/HandWindow/tests/UhdProbe.md.
- [x] 1.5 Verify 720 by 1280 live texture reuse at 360 by 640 on Apple M4. The 450 by 700 window preserved offsets, top and bottom colors, and mixed the one-pixel stripe samples to RGB 128,0,128. Checked release of the framebuffer, depth renderbuffer and texture. Native-size and larger windows remain unverified on this display.
