## 1. Scene
- [x] 1.1 Draw compact tools and live orientation
- [x] 1.2 Verify layout and basis with headless tests
- [ ] 1.3 Verify Full HD native pixels and pointer behavior

## Evidence
2026-12-13: release Wang checked src/main.wang. tests/scene.test.wang: 20 interpreted and 20 native passed, zero failures, zero unsupported. Includes 552, 719, 720, 902, 1440 and 3840 px layout vectors and camera rotation checks. No window was opened; native pixel and interaction verification remains pending.
