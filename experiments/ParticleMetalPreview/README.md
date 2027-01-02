# BPI1 own-target Metal instance preview

Maintainer-only experiment; not imported by default engine/Canvas modules.
The pure BPI1 packet is the already-qualified source at
`f83bbe719d284f6dbc8c26d9e6285edf1cdaf0a3`, Wang 1.0.11 / BlackEngine >=0.5.0.
This test renders only four synthetic 8×6 targets owned by the probe. No
screen, window, arbitrary app memory, display capture or user data.

The actual pure Wang emitter generates exact BPI1 packets from existing Pool
and Simulation curves and PixelInstances authority, then a separate Python
reference supplies the independent clipped pixel/order expectations. Both
the packet and reference bytes plus shader are hard-pinned before creating
a Metal device. The developer host uses one 32-byte BPI1 record per instance;
the Metal vertex stage generates its six triangle vertices from vertex_id
(no CPU per-vertex array). Each consecutive run uses an actual instanced
draw and selects straight alpha or additive blending. The probe renders to
private RGBA8Unorm textures, blits into a 256-byte aligned shared row buffer,
waits for the actual completed Metal command with no error, and compares
all RGB bytes, opaque alpha and untouched zero padding.

## Actual, not estimated

Official Wang 1.0.11 Mac ARM64 CWANG=0 strict ownership 97 functions/5 modules,
zero diagnostics; actual emitter and independent oracle exact. Apple M4
real offscreen Metal command completion: 4/4 complete RGB144-byte images
exact (0 mismatches, maximum channel difference0), alpha/padding pass.
Instances and ordered draws:

| Cohort | Instances | Draws | actual complete RGB SHA-256 |
| --- | ---: | ---: | --- |
| A B A | 8 | 3 | dbb0c26bf9f040dcd0f136bb6df21cea3afdbecb8d5d81631094eb40a61686ac |
| B A | 5 | 2 | 8d060eb993c9fb5181ce75e77955930c8ab65240bb8df896f27b92d933624e6e |
| A B (same five records) | 5 | 2 | 6de0b3fc4cf360ff9107533ecce2b75058653bf146912442de9654a4ddd7c80e |
| Empty | 0 | 0 | 6e0470288b1d60521bef400d7bfe5e6a70e6f94b476b47bb3abb673d996bad29 |

The same-five order reverses actual overlap colors, not merely record
order. The two same-size tamper controls (shader and BPI1 packet) each
return2 with SHA refusal and zero device stdout before GPU construction.
The exact portable verifier in this directory was executed, not a later
unrun conversion. See `ActualReceipt.json` for exact source, fixture, raw
tool/terminal and executable hashes. Raw actual receipt SHA256
`ac6d2a260f8b10c9dbc0b14a26b1ebba7052785c6eba7c880e9a271c3882e54d`; verifier SHA256 `4db95bbbc4b4c2fd913fc3cd20d6efdf1190af9a8f6b54483e8facdce7ae7807`.

## Explicit maintainer reproduction

On Apple ARM64 with the matching official Wang compiler and Xcode SDK,
from the repository root:

```sh
python3 experiments/ParticleMetalPreview/VerifyParticleMetalPreview.py   --repo-root . --wang /absolute/path/to/official/wang   --output /absolute/path/to/fresh-private-output --run-own-metal
```

The output directory must not exist and is caller-owned. The verifier
pins the compiler and exact product/experiment bytes before materializing
an isolated copy, rejects optimized Python, uses empty PATH/private home
for Wang, uses the SDK clang only for this developer qualification harness,
and retains raw logs/fixtures under the explicit output directory. No
external C toolchain or process is a dependency of BPI1 or the normal
engine/runtime build.

Scope is the certified integer half-open rectangle cohort and these tiny
exact RGB fixtures, not arbitrary fractional coverage, all hardware blend
rounding, texture atlas, full Canvas planner, physical window or shipped
provider, native allocation/RSS, real-time/FPS or throughput. Existing
CanvasSystem, Render, batching and default renderer are unchanged.

## Wang 1.1.0 active-record page qualification

The separate `ParticlePixelEmitStock110.wang` maintainer fixture reconstructs
the same four historical BPI1 packets from the current regular builder's
active generation in pages of at most two records. The test supplies its
known 8×6 header, checks every page's identity/count/cursor, stale-generation
refusal and terminal empty page, and compares the tiny assembled packet with
`Snapshot()` before emitting it. It does not promote a page to a standalone
packet or promise a zero-copy production renderer.

Actual on Apple M4 ARM64, official Wang 1.1.0 with CWANG=0: strict ownership
5 modules / 125 functions / 13 structs, exact four emitted wire hashes and
the independent historical oracle, then 4/4 completed offscreen Metal
targets with every RGB byte identical, alpha/padding intact and zero channel
delta. The same-size shader and packet tamper controls each refused before
GPU device creation (exit 2, zero stdout). The existing Metal host, shader,
manifest and independent oracle were unchanged; the developer-only SDK
compiler/linked probe ran in disposable owned scratch and was cleaned.

See `Stock110ActualReceipt.json` for exact stock, current source, fixture,
command and RGB digests. The historical 1.0.11 verifier above remains pinned
to its original sources/compiler and is intentionally not a 1.1.0 wrapper.
For a fresh maintainer qualification of the 1.1.0 fixture, stage only its
eight receipt-pinned files in independent owned scratch, run `wang check
experiments/ParticleMetalPreview/ParticlePixelEmitStock110.wang --ownership`
and `wang run experiments/ParticleMetalPreview/ParticlePixelEmitStock110.wang`
with the verified 1.1.0 compiler and CWANG=0. Compare wire bytes and
`python3 -I -B scripts/ParticlePixelReference.py` output to the unchanged
manifest before constructing the private offscreen probe. Retain the same
pre-GPU refusal controls, exact terminal checks and cleanup. This evidence
is scoped to four tiny synthetic targets, not a released graphics provider.
