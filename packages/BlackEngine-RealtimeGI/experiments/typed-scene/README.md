# Typed stock GI indexed-scene preview (candidate only)

This directory is a maintainer experiment, not a default BlackEngine dependency or deployed stock provider. `ScenePreview.patch` contains exactly two Wang source additions, materialized only in a fresh private scratch by `VerifySceneCandidate.py`. The normal engine source graph remains on official Wang1.0.11. The experiment explicitly requires the frozen private Apple ARM64 Wang1.1.0 GI candidate compiler identified by exact SHA256 in `SceneCandidate.json`; it is **not** a public released toolchain. The manifest binds the known private e5+ARM+GI source candidate and actual stock asset receipt, and exact engine source bytes from public `bb3b8add`.

The synthetic indexed scene uses one emissive box shell and a snapped centre point with bounded sky; a committed dirty movement creates a second scene. It uses the existing `IndexedOwner`, `PublishPacket` and immutable BGI1 request, then operation-specific typed Sys GI session open/submit/poll/read/discard/close, and checked BGR1 readback with the existing wire digest validation. No raw provider handle leaves the candidate adapter, no CPU fallback claims GPU execution, no fake pending cancellation, no desktop or display. CPU reference and independent numeric Python oracle establish expected bytes; `ValidResult` alone is only shape and input binding. The private frozen Metal shader predates the later negative endpoint correction; this experiment's point is at exact cell centre and no correction parity beyond these fixtures is implied. A future new exact provider qualification must include that endpoint case and actual current toolchain before stable admission.

Explicit maintainer command (on approved Apple ARM64 own offscreen Metal only):

```sh
python3 VerifySceneCandidate.py --source-root <exact-engine-checkout> \
  --compiler <exact-authorized-private-candidate-wang> \
  --receipt <fresh-explicit-receipt-file> --run-own-metal
```

The verifier checks the exact source/patch/compiler hashes before building, copies only the bounded checked source closure into a private temporary directory, sets CWANG=0 and empty PATH, and requires strict ownership, native build, genuine terminal provider readback and exact observed outputs before emitting a receipt. It does not fetch, install or modify a compiler, mutate the engine checkout, launch a visible window, access user media, or execute any external runtime program from Wang. Python is developer-only orchestration/oracle. No realtime throughput or broad renderer/lighting/other platform claim.

## Actual candidate-only qualification

Actual exact frozen compiler SHA256 `c3af6b906f918b0aa1904a40d21f21dee161a1e3b1116a4d8c0d7452b4e5b5fb` (reports Wang1.1.0; private candidate only), stock GI asset `374f92e49cb72658ac285632c757c375781a9d4832cc0a3f2e7aa79cedf41378`, Apple ARM64 M4, CWANG=0 and empty PATH. Strict ownership zero (707 functions/22 modules), actual native `--no-plugins` build and own-headless typed Metal provider execution exited 0. Initial and moved `IndexedOwner` each produced independent exactly 16540-byte BGI1 and actual GPU 49224-byte BGR1, both byte-equal to the Wang CPU reference and independent Python oracle:

| Scene | BGI1 SHA256 | BGR1 SHA256 |
|---|---|---|
| Initial revision2 | `7112e0eda0fe8ec4d11c629bf6f87231bf711cf2bd7c636916e2edd386e0be47` | `d6acc99b908d909ecd705a0ab03a529ed41cadc200853cf241098977082a0b6e` |
| Moved revision4 | `9b5cbba3c69af97d49480881e59839765533aaf9b5875d28dfb1128c82ede76e` | `cc9f982ea31f7991a67729cf3384674efe10902ff6d0648b00ba4c78c53e718e` |

Each scene has 4096 cells, 42 exact occupied shell cells, one centre point, bounded sky, 5 steps/2 bounces and work bound389120. Verified output cap refusal, invalid request, busy and early read/discard/close refusal, caller request mutation after submit, exact terminal single read, next request after indexed dirty movement/light reseal, third genuine terminal fence discard and complete close. Raw own-Metal stdout SHA `5e1a85319ce3d62f33b0c4fcc534c2fa925a63ad0352ca81624aafbfca1ae073`; private full receipt SHA `4f383b988dc8c5dc9389c0d6fd06ff6025035bf93752d3074cf33b223f250759`. Public structured [QualificationReceipt.json](QualificationReceipt.json) retains exact portable stdout and raw digests without machine-specific build location. This does not qualify the old shader against the later negative endpoint fix, display, full renderer, realtime scale, another GPU/platform or public stock release.
