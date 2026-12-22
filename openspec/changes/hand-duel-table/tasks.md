## 1. Play a card and command a unit
- [x] Verify keyboard handoff from a hovered card, capture loss immediately before release, repeated press and a new legal play. [M4 HD results](../../../examples/HandCanvas/Duel.md#卡面视差和键盘对战) use in-process events.
- [x] Check keyboard placement and attack against the pointer trade and full victory hash. Verify focus loss, modal dismissal and direct selection of a moving hand card.
- [x] Isolate parallax, themed particles and foil at a fixed clock. Check four paintings, numeral exclusion, six-second loops, activation edges, card backs and units. See [HD evidence](../../../examples/HandCanvas/Duel.md#卡面视差和键盘对战).
- [x] Check fan geometry, easing, cancellation, legal play and independent unit health in VM and native.
- [x] Use native events to cancel a drag, summon, attack and restart. Compare HD and 4K state. See [M4 evidence](../../../examples/HandCanvas/Duel.md).
- [ ] Verify physical input on a 4K display.
- [x] Reflow the fan before release, show the legal insertion slot, keep simultaneous landings independent and pick moving units at the rendered ellipse. VM/native 19 tests each, HD and 4K OpenGL AppKit rehearsal. See [formation evidence](../../../examples/HandCanvas/Duel.md#抽牌让位与移动命中).
