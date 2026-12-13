## 1. Delivery
- [x] 1.1 Implement single-view Game toolbar and preserve dual seats
- [x] 1.2 Verify width budgets, compile Editor and validate OpenSpec
- [ ] 1.3 Verify 1920x1080 pixels and native input only when window tests are authorized

Headless Windows: game_aspects, shot, game_frames and toolbar passed 42 tests
on each backend, with no skips or unsupported files. The width test includes
all integer widths from 552 through 1668 for three modes. Editor native build:
build/game-header-81039bc86d064fdead7dbe60a5ae0056. No GUI or player launched.
