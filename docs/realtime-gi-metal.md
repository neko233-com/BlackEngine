# Exact integer Metal GI development witness

## Historical initial real seven-fixture witness

The original source and manifest at immutable BlackEngine `f0e0ad3a345bf15b1f814987b326445b5564b21c` are retained as historical evidence; the current files implement the later DDA endpoint clarification below. The following original seven results and exact original shader receipt reflect that earlier revision, not the corrected tie-blocked result.

The pure Wang source module src/graphics/RealtimeGiMetalTransport.wang emits
the fixed operation-specific MSL shader. Two kernels implement existing BGI1
direct-light DDA and one Jacobi bounce. Each thread owns one probe cell;
three scalar u32 channels are stored explicitly (no vector storage padding).
The exact validated request's bounded work count, dimensions and point list
are the host's authority. Distance/attenuation and boundary fraction
comparisons use integer products/division (Metal long/ulong); material
reflection, sky, saturation and averaging are the existing Q8 reference
semantics. No floating shader lighting, arbitrary shader submission, CPU
fallback or GUI texture upload disguised as compute.

Actual developer-only headless Apple M4 Metal GPU, runtime-compiled exact
MSL source on the existing SDK, two real compute pipelines. A request buffer,
direct field and two separate ping-pong buffers; output buffers were poisoned
before submission. Separate ordered compute encoders direct and each bounce
in a real command buffer, real completion handler/fence with bounded wait,
status Completed and no command error, then shared-buffer readback. The
maintainer harness assembled BGR1 header/digest independently and compared
all result bytes against the pure Wang CPU reference. The first fixture also
matches independent Python struct/geometry oracle in the preceding wire phase.

| Synthetic fixture | Cells | Bounces | Work bound |
|---|---:|---:|---:|
| Independent point+sun+corner | 27 | 1 | 729 |
| Non-axis shadowed point+sun | 75 | 2 | 15600 |
| Emissive wall, four bounces | 175 | 4 | 33600 |
| Exact intersecting-plane endpoint | 27 | 1 | 1404 |
| Tied-neighbor obstruction | 27 | 1 | 1404 |
| 16 lights + saturated accumulation | 27 | 2 | 14148 |
| Short ray/no false sky escape | 27 | 1 | 162 |

All 7/7 exact BGR1 SHA256 matches, pinned final raw GPU receipt
4680bfb43819a2bcfe4daa0da30937b38d049ea1fc1aec537264c96761c2814e.
Exact emitted shader SHA256
96efc3355908a26dddf4f69976bdd1994a179973169248fe3ca66a7540ea87e3;
all fixture identities are in tests/fixtures/RealtimeGiMetalManifest.json.
Two intentionally tampered shader/request inputs refuse exact SHA mismatch
before device admission, no GPU work and empty stdout. Final harness pins
all fixture bytes and shader prior to touching Metal; it is not a production
generic request parser.

Tiny measured command-buffer GPU durations 12.625–141.042 microseconds on
this one Apple M4 run, excluding host compilation/setup and not a frame-rate,
large-scene, full-GI or physical visible-display measurement. No Windows,
Linux, mobile or shipped Wang provider claim.

## Maintainer reproduction of the current corrected witness (not runtime dependencies)

Use official Wang 1.0.11 and an existing Apple development SDK/Metal host.
Run inside an owned temporary directory, no installation or outside files
required. From the repository root, with a verified Wang CLI:

    proof="$(mktemp -d)"
    wang run tests/RealtimeGiMetalEmit.wang > "$proof/IntegerGi.metal"
    wang run tests/RealtimeGiMetalFixtures.wang > "$proof/fixtures.out"
    python3 -I tests/fixtures/RealtimeGiMetalDdaOracle.py "$proof/fixtures.out"
    python3 -I tests/fixtures/MaterializeGiMetalProof.py "$proof"
    sdk="$(xcrun --sdk macosx --show-sdk-path)"
    xcrun clang -isysroot "$sdk" -fobjc-arc -O2 -framework Foundation -framework Metal tests/fixtures/RealtimeGiMetalProbe.m -o "$proof/MetalProbe"
    "$proof/MetalProbe" "$proof"

The Objective-C probe is a development-only independent execution comparator,
not a shipped program, foreign Wang FFI interface or user tool requirement.
It only accepts pinned synthetic exact data and shader; source, CPU solver,
wire and kernel generator are Wang. The later compiler-owned typed stock
provider must own and validate arbitrary supported BGI1 requests before
dispatch, bind immutable request/digest and real fence/ticket to a session
generation, and return checked BGR1 without external C tools or runtime child
process. This development witness proves the kernel, not that the public
Wang compiler currently offers a typed GI compute API.

## Corrected negative endpoint/tied subset and exact work exhaustion

The current developer-only MSL `gi_visible` now ports the exact already-qualified Wang CPU `VisibleGrid` correction: reaching `floor(endpoint)` is not sufficient for a negative point ending exactly on a grid plane. Inspect every tied nonempty neighbor subset at t=1, even a negative endpoint whose floor cell is the current probe cell; examine the next fraction once beyond the step budget but never cross or inspect after that budget, with exact target/no-direction/beyond-end handling. All other integer kernels, BGI/BGR layout, host synchronization and six-direction transport stay unchanged. This is not a change to or deployment of the separate historically frozen private typed stock provider.

Independent `tests/fixtures/RealtimeGiMetalDdaOracle.py` determines visibility via closed rational segment/slab intersection and distinct crossed plane times, not the incremental DDA. It checks complete point-only BGI1/BGR1 bytes for the two original tie fixtures and six new 5³ black-occupancy point scenarios. Developer-only Python is not a runtime dependency. Actual official Wang1.0.11 Mac ARM64 CWANG=0 strict shader 2/2 and fixture123/4 zero, full BGI/BGR CPU output exact independent8 and manifest13. Actual Apple M4 developer-only headless Metal issued 13 real command-buffer completions/readbacks, all complete BGR1 bytes matched CPU, including those independent8.

| New independent scenario (probe) | Red irradiance Q8 | Work bound |
|---|---:|---:|
| Negative face open | 960 | 1625 |
| Negative face blocked | 0 | 1625 |
| Negative corner open | 832 | 1625 |
| Negative corner proper tied-subset blocked | 0 | 1625 |
| Last endpoint crossing exhausted | 0 | 3250 |
| Last endpoint crossing admitted | 624 | 4875 |

Six of the original seven result digests are unchanged. Original `tie-blocked` request is byte-identical `087ed06652545d20b61d19b082823e849f403b1ec0cf50ee6177f6315965332a`; its corrected conservative BGR1 result `040eb0c65f10a872810881166ded5787f8f19737d03f681d03be7e91a2d79337` exactly matches both independent slab oracle and CPU/real Metal, superseding historical `3b905628aee37be2467757ed7d70d17b228c0000af413f3b098df6818028b094` only for this current corrected source. Exact current shader SHA256 `f9b161166411d4ffe4b01edd7c8e54e1302cfe8344053f0e2e8ea19f115cafef`; current manifest contains all 13 exact request/result identities. Actual raw GPU stdout SHA `6e832385f8a18d20d310af4598373f0dd25a99f6109799c9502294666ede4900`; independent actual oracle SHA `ed9044484bc9cdb23f24b8dd8554b709bf3df41c5e2deddb182b96e0a8a144df`. The private runner initially expected14 lines but the existing probe emits a device-intro line plus13 results and terminal (15); verified retained exact successful RC0 stdout, no duplicate GPU dispatch, then executed both intended tamper controls. Modified shader and modified request each RC1 with no stdout and `fixture SHA256 mismatch before GPU admission`; all inputs verified before touching Metal. Exact public-safe [actual receipt](../tests/fixtures/RealtimeGiMetalDdaReceipt.json) preserves raw hashes and all thirteen results.

Tiny actual command-buffer GPU times 8.875–111.500 µs in this one bounded synthetic witness; no production FPS, GPU raster, display, full renderer, commercial Lumen parity, shader arbitrary requests, platform breadth, runtime external program or official typed-stock provider claim. The existing candidate-only typed Scene/Pipeline demonstrations retain their exact older protected provider limitation; future stock admission requires a separate source/asset reanchor and actual compiler/host qualification.
