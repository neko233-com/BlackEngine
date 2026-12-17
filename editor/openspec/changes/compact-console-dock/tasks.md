## 1. Console and evidence

- [x] 1.1 Adapt toolbar, page and details to a translated, narrow dock.
- [x] 1.2 Exercise native hits, filtering, wrapping and resize in a standalone fixture and validate OpenSpec.

Native probe: build `tests/compact_console.wang` with `wang build-bin --backend native --no-plugins` in a fresh output directory, copy `../wang-gui/fonts/private` to its `fonts` subdirectory, and run the executable there. It checks local hit bounds after both X and Y translation at 15 widths and captures 220, 228 and 400 px panels. This is a standalone Wang GPU probe, not an installation or desktop end-to-end test.
