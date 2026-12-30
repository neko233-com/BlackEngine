# BlackEngine 0.5.0 — scoped Headless qualification

**Published:** [BlackEngine v0.5.0 scoped release](https://github.com/neko233-com/BlackEngine/releases/tag/v0.5.0), exact frozen source `bbf0a044d79efae27a9ee8a3a1170c95be8c83d3` / tree `483e54468593ace5162c961ed196d99e7ddd2b07`. Both native Headless targets completed actual native qualification; Web Dungeon2D NodeProof completed its separately scoped real Node/Wasm replay. Nine exact assets are available (three packages, target-specific SHA256SUMS and target receipts). The previous v0.4.13 Full distribution remains global Latest. Nothing here represents a Full installer, Windows/mobile binary or physical GUI/GPU/browser validation.

This is the software-rendering executable from the root package entry
`src/main.wang`, not the old Full desktop installer, Editor, SDK, or an engine
Hub. The only admitted native targets are macOS ARM64 and Linux x64, each on
its actual machine. Web gameplay is a separate scope requiring its own
actual consumer and receipt; installing the Wang Web Embed SDK alone does
not qualify a BlackEngine Web asset. Windows, Android, iOS, GUI/physical GPU,
and full editor packaging are not admitted by this procedure.

## Frozen input

After the engine owner freezes actual 0.5.0 source, use the exact public
`neko233-com/BlackEngine` commit and tree. Root `wang.toml` must be
0.5.0, entry src/main.wang, and its committed v3 lock must select exactly
Spine2D v1.1.0 at fbeee70e64f100e0ebd3ac1917fb471a1c5a6bc0.
Compiler target lock must be the official scoped Wang 1.0.11 release
503819800 / 4491d07a67493b749f6df4d2ac8d5968e13a9c49.
An installed compiler with another digest, another release, development
snapshot, older fallback, or merely matching version string is unacceptable.

## Native target

Use a clean exact checkout and one owned build. Acquire the pinned Git
module with explicit commit; stop any Git transport before strict check,
source VM oracle, and stock CWANG=0 native build. Retain the exact build
stdout/stderr and strict result. The build witness schema is
`blackengine.headless-build/1` and must bind tag, commit, tree, root manifest
and dependency lock digests, target, compiler and official target-receipt
digests, actual binary digest/extent, strict diagnostics zero, actual source
VM 64×48 PNG SHA, and actual build-log SHA. A witness from the preview or
a different source cannot be reused.

The packager receives this witness and independent exact witness SHA,
verified source/target/compiler and its existing binary, and replays only
the small native smoke on the actual target with empty PATH: version
0.5.0, 64×48 software plan, complete PNG with CRC/geometry/deflate extent
and equal VM bytes, and invalid width refusal. It does not rebuild or
automatically publish. The emitted ZIP has exactly five ordinary files:
binary, distribution manifest, usage text, original upstream Wang MIT
license and exact target stock runtime notices. The latter are not a
claim of BlackEngine root licensing.

Native output has three target-exclusive assets:
- blackengine-0.5.0-<target>-Headless.zip
- SHA256SUMS-<target>-Headless.txt
- blackengine-release-target-<target>-Headless.json

Example verification in a physical owned directory:

```sh
python3 -I scripts/EngineHeadless.py verify --target macos-arm64 \
  --receipt /physical/owned/blackengine-release-target-macos-arm64-Headless.json \
  --approved-receipt-sha <independently-reviewed-64-hex-SHA>
```

Linux qualification is a manually dispatched standard ubuntu-24.04
public runner. Its workflow commit must equal the exact product dispatch
commit, and checkout/tree must match. Fetch just the official Wang Linux
archive and extract exactly one regular executable wang, verify pinned
digest, install exact Spine tag, then use the same script and upload
native scope plus bounded build evidence. Producer self-hash is not
independent approval; independently verify run/job/attempt/source/workflow,
artifact ID/digest/size and receipt before publication. No write permissions.

## Publication (owner after independent actual proof)

Prior Full Latest is v0.4.13 (release 500926543). Record its exact current
six API asset IDs/digests before release and verify unchanged after
every mutation. Confirm `v0.5.0` tag absent or already peels to this exact
source; never move it. Confirm release policy appendable, current stable
scope and exact existing release/asset identities, no unexpected asset.
If first target, create immutable source tag once, create draft only
with the three target-exclusive names, verify every uploaded API
asset's exact ID/name/digest/size/state and tag/tree, then publish
draft=false, prerelease=false, make_latest=false. If adding a later
target, upload only its new unique names, never use --clobber; verify
all prior target asset IDs/bytes/digests and receipt unchanged. Stop
on a mismatch, partial upload or unexpected name; recompute and review
a fresh dry plan for exact existing state. Do not publish global
SHA256SUMS.txt, use Full names, promote Latest, or change the old Full
installer/catalogue. Direct tag/asset links are the scoped download path.
