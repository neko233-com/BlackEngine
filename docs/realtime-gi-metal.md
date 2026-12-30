# Exact integer Metal GI development witness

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

## Maintainer reproduction (not runtime dependencies)

Use official Wang 1.0.11 and an existing Apple development SDK/Metal host.
Run inside an owned temporary directory, no installation or outside files
required. From the repository root, with a verified Wang CLI:

    proof="$(mktemp -d)"
    wang run tests/RealtimeGiMetalEmit.wang > "$proof/IntegerGi.metal"
    wang run tests/RealtimeGiMetalFixtures.wang > "$proof/fixtures.out"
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
