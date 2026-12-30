# Scoped real Web gameplay proof (Node)

This example uses the actual BlackEngine Dungeon2D model and current
GameProtocol.ReadInput/PoseLine through the existing BE-GAME/1 Web host
game.mjs and gameplay.mjs adapters. It is a bounded acceptance fixture, not
a complete browser product or general dungeon application.

Require the exact Wang 1.0.11 compiler and official Web Embed SDK, prepare
the exact gameplay runtime cache with tools/web-runtime.ps1, then:

    pwsh -File examples/web-dungeon-proof/Build.ps1 -Root /absolute/private/cache -WangExe /absolute/wang -Out /absolute/new-proof
    node /absolute/new-proof/Verify.mjs

Build checks the fixed source under strict ownership and compiles the real
three-module source graph in an isolated project. The output carries exact
gameplay runtime bytes, the existing BEWANG-BUNDLE/1 marker, and the actual
compiler bundle. source-graph.json records exact embedded source and adapter
paths/hashes for independent verification. The output is a candidate proof;
only a passing Verify.mjs execution qualifies this scoped Node replay.

The 7×4 map has a locked door, key and exit. A synthetic tick applies at
most one legal cardinal movement. Replay state contains at most six accepted
moves in the Wasm instance's own virtual filesystem; blocked/invalid input
never appends. Two independent Wasm instances prove state isolation, key
collection, door gating, escape and reset, and every frame checks all 68
BE-GAME/1 floats. Invalid tick/mask and bundle marker controls refuse.
This fixture does not establish general replay scalability, renderer/GPU,
physical input or a browser/device/full-editor distribution.

## Actual scoped Apple ARM64 / Node result

Official Wang 1.0.11 compiler and required host, exact scoped Web SDK and
gameplay runtime verified. Strict ownership diagnostics 0. Actual Node 26.15.1
replay passed both independent sessions and all expected pose values, six
legal path moves, key and door admission, post-escape refusal, reset and
instance isolation; two malformed frames and two malformed bundle controls.

The five reused public source/adapter blobs were read at BlackEngine commit
a8e8f0ea6516f65f5efc4e212f863620d0eb1b7a (tree
9b29d87259776598a7842186bbf3b7bcb363a691). The new example source and its
exact graph paths/hashes were independently bound in the generated proof.

- gameplay.wasm: 4,507,437 bytes, SHA-256 94eecc574b0b706b08a6057fe02bf253a7cadedf8fb2d34f2c5440d14235fb9f
- Compiler bundle: 19,997 bytes, SHA-256 dd854bd2cf89144be8e51b62578a683fac7905dece61d68e8798bead3d34923d
- source-graph.json: SHA-256 0ed5d61e6a1cc26f700ff1a63731d83a7ac06383c159f0408295819880a5cc51
- Actual Node result: SHA-256 ff5f1cfaaace5bc223a3731fc39ff60acd5de138cee7212522e7a9b7612c0f7d

No physical browser, GPU or full-editor distribution is inferred. The scoped
proof output may be bound to a later exact engine release source only after all
listed public source files are confirmed byte-identical at that release.
