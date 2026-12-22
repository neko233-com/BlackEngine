## 1. Independent core

- [x] 1.1 Write and run focused failing tests before adding the implementation.
- [x] 1.2 Implement the GLSL fragment, CPU sample evaluator and history state machine.
- [x] 1.3 Validate standalone dependency graph, strict ownership, VM and native tests including missing samples, depth edges, motion sign, clipping, bypass and discontinuities.

## 2. Host integration

- [x] 2.1 Validate shader compilation, ping-pong attachments and native Full HD color readback in Tidal Garden.
- [x] 2.2 Compare reprojected output against identical history with the motion field disabled and against a reset history. Verify linear highlights before display.
- [x] 2.3 Check the separate edge pass with focused CPU tests and a fixed Model Studio view.

## 3. Evidence

The [Tidal Garden proof](../../../examples/TidalGarden/README.md) on macOS Apple M4 used 1920×1080 offscreen targets. The GPU calibration checked motion, depth rejection, a changed camera and spatial filtering against CPU samples. Floating-point readback retained red 1.5 and blue 2.5. The color pool reported seven exchanges including two during calibration and no capture copies.

Rebuilding the previous frame gave identical pixels. Disabling both motion RG and previous depth B changed 366406 RGB pixels. Resetting history changed 781342 pixels relative to the same resolved frame. These are distinct comparisons, each counting any RGB difference.

The two [edge cases](../../../packages/BlackEngine-PostFX/tests/EdgeAA.test.wang) passed in both VM and native execution. Model Studio recorded 7423 changed RGB pixels in one 1920×1080 comparison with fixed geometry and camera. No image-quality score, GPU duration, physical HDR output or other host is inferred.
