# BlackEngine Editor UI Layout

Independent pure geometry/CPU paint source package, version `0.1.0`. Requires Wang `1.0.11` and BlackEngine `>=0.5.0` (the latter declaration does not claim all future versions tested). `Paint` is locked to immutable `wang-gui` `drawlist-v0.2.0`, commit `04dbca45702e3a9f7bfe54e6d864028c843f3e98`, subdirectory `drawlist`.

`src/GridLayout.wang` is the single layout authority moved from `editor/src/GridLayout.wang`. Existing extension code imports that exact moved module. `GridPaint.CreateCards`, `CardAt` and `BuildCards` expose the same model, not a second layout implementation. `BuildCards` validates all admitted rectangles, counts, semantic IDs and budgets before publishing a private DrawList packet. Failed frames expose no packet or hit data. `CardFrame.Data` is detached caller-owned bytes; mutating it does not preserve the original SHA identity. `CardFrame.TopHit` uses the retained accepted draw geometry. Labels, editor widgets, visible windows, GPU/IME and physical input are outside this package scope.

The original card model retains its public observation alias for existing callers. Fit operations and reads use the actual backing slots, not a rebound public alias. Truncated backing refuses layout (including empty layout) and paint. This is a bounded storage and geometry check, not authentication of every mutable public model field.

## Verified scope

Official Wang 1.0.11 Apple ARM64 compiler SHA256 `da1e03b7ec26f5a51114ba8cb23aaad987791f16a361fcdc2c4cd2a0422f9f9b`, `CWANG=0`, exact installed lock SHA256 `b24ac4f69eaa1ab340dce1f9350faa7c197299b3b155a381382b8089866a370e`. Strict package and both test entry graphs report zero diagnostics. Original 12 layout tests plus 3 paint/hit/authority tests passed on source VM, WBC and native (45 total executions), no skips/unsupported. The 7×5 fixture checks exact RGBA pixels, 35 clear + 10 painted work, clipping and semantic IDs. Forged count, overflow, command/hit limits, invalid ID, detached alias rebind and cleared backing refuse or preserve the prior frame as specified.

Run from this directory with the exact locked package installed (`wang get .` without `--update`):

```sh
CWANG=0 wang check . --ownership
CWANG=0 wang test tests/GridLayout.test.wang --strict
CWANG=0 wang test tests/GridPaint.test.wang --strict
CWANG=0 wang test tests/GridLayout.test.wang --wbc
CWANG=0 wang test tests/GridPaint.test.wang --wbc
CWANG=0 wang test tests/GridLayout.test.wang --native --strict
CWANG=0 wang test tests/GridPaint.test.wang --native --strict
```

This is not a full editor qualification, platform GPU or hardware acceptance, and no other target was tested by this phase.
