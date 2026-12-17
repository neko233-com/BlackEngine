## Context
The gameplay adapter owns simulation and the ordered 1024-sprite batch. The pinned simulation returns fresh state each step and also powers software replay.

## Decisions
Create an isolated sibling project, verify the normalized source digests and add a StepWithHits adapter. The original Step API remains available. The hot gameplay path reuses the session's hit buffer and BMFont glyph slots, independent of copies of GameState. Dependent project scripts communicate through damage_binding.wang. Advance once per simulation step before adding new hits, never on draw. Overflow evicts the oldest number, not individual digits. Emit complete decimal values only when there is space before the HUD reserve.

## Scope
Runtime templates, standalone project generator, project tests and documentation only. This is a bitmap digit component for the game's 16-column grid; it does not implement arbitrary BMFont file parsing or arbitrary scene components.
