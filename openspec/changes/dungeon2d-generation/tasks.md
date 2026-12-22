## 1. Red

- [x] Define the playable route and invalid layouts first and record the failing test.

RED on macOS with local debug Wang. The initial test import failed before the module existed. After adding marker checks and movement, `test tests/Dungeon2D.test.wang --strict` ran 3 VM tests. `LockedPathAndCardinalSteps` passed, while `RejectDoorBypass` and `RejectKeyBehindDoor` received an empty error instead of `door_bypass` and `key_unreachable`. This reproduced both gameplay failures before adding progression checks.

## 2. Implementation

- [x] Generate a bounded, seeded, editable room tree and sealed exit corridor.
- [x] Import authored layers, reject invalid progression and share collision rules with path queries and movement.
- [x] Add a separate native headless example with an optional engine HD rendering path.

## 3. Verification

- [x] Check ownership and compare focused VM/native tests, deterministic digests and progression.
- [x] Document commands, budgets, diagnostics and unverified boundaries.

## 4. Native expedition

- [x] 4.1 Exercise movement, restart, three-floor completion and failed checkpoint restoration before implementing the demo. Initial strict tests failed on the missing Expedition.wang. The first negative tape WWWW proved walkable, so the collision case uses the previously verified WWWWASD sequence.
- [x] 4.2 Add the interactive demo with a separate GUI lock, bounded in-session replay and an explicit proof entry.
- [x] 4.3 Verify ownership, focused strict VM/native tests and the windowless route. Four tests passed on both backends, including the 4096-move save boundary. The native demo checked 23 modules and reached floor 2 at cell 894, 24 steps, digest 165432782.
- [x] 4.4 Verify one 1280 by 720 native back-buffer frame. Apple M4 readback on frame 11 had 921600 nonblack pixels and RGBA8 CRC32 3861020314. The input came from logical replay. Physical keyboard input, displayed timing and other hosts were not tested.

The generation tests also failed before the generator existed. The first implementation incorrectly averaged linear IDs for vertical doorways and failed both seed tests. Locating the door by stepping along the corridor fixed the bypass. The resulting strict VM and native runs each passed four authored-map tests, two seed tests and one real Tiled layer import. The default headless run in both modes reached cell 885 in 176 steps on digest 645041107. The native WASD example also rejected two wall collisions. Both example entries passed ownership checks. Integration produced a 1280×720 offline frame at step 24, frame_hash=-4277451645037062.
