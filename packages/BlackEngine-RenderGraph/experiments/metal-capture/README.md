# Developer-only async Metal capture preview

This is an **isolated maintainer experiment**, not a BlackEngine default
build, distributed C library, current Wang 1.0.11 API or application
runtime dependency. It complements the actual pure RenderGraph
CaptureTap proof, but does not yet connect arbitrary BlackEngine game
renderer targets. Real typed core integration and a qualified compiler
must supply the single provider source; remove this preview when that
path is available. Do not apply this patch to working Wang source or
use it as a raw foreign ABI.

`MetalCapturePreview.patch` is only the additive candidate delta against
the exact public Wang commit `5d81089b5d613349f112ca504d4e123512fcfdea`:
existing GuiMetalProvider.m SHA f6dfa066c9ac83101ce4196e46e41f0ffe48540df14404a2d7d9679883d47e9e
and header SHA 0501dbabe4ba63ca10054b53fe770bef7891cb43aa7a8e49fc5bac3768095ac8.
Neither existing full provider source nor compiler binary is copied into
this directory. `CaptureProbe.m` is an own synthetic developer witness.
`verify.py --maintainer --wang-source ABSOLUTE_EXISTING_GIT_REPO` uses
only the exact local Git objects, verifies all hashes, patches a private
temporary directory, invokes Apple's maintainer SDK and runs one
bounded offscreen probe with empty PATH. No network or real desktop/
window/screen/audio/camera/user file activity. Only run on an authorized
Apple ARM64 development machine; no automatic CI or app use.

## Actual scope

Existing stock GUI renderer's submit waits for its own Metal render
completion. Its immutable committed texture and exact generation are
then retained for **a separate asynchronous capture blit queue**. The
capture operation itself has no command wait, no per-frame CPU pixel
copy on submission, and uses fixed aligned staging buffers. Four
capture sessions, each 2–8 staging slots, globally bounded to 256 MiB
staging; retained immutable frame textures add bounded logical footprint
(no measured GPU memory claim). A true terminal GPU command permits
one ordered detached consumer copy of active RGBA rows with zero
padding, or terminal discard. No guessed cancel or early reuse.
Source close prohibits subsequent submits while pending captures
retain their old texture. TLS owner token rejects foreign/stale, and
owner exit retires buffers only after actual terminal commands.

The developer-only same-translation-unit harness uses a genuine
Metal shared-event gate to hold the private capture queue; no such
test operation exists in the provider ABI. Actual Apple ARM64:
pending read/discard and busy close rejected while gated, independent
render queue produced a second committed frame while copy held,
source closed before copy readback, stale frame generation/capacity/
foreign owner and short/non-oldest reads refused. Both retained 7×5
red/green RGBA targets matched every byte, with 256-byte stride,
1,280 total bytes each and exact zero padding. Actual owner exit
with blocked GPU command kept registry slot unavailable until signal;
all four contexts then reusable; terminal discard exact. Raw actual
stdout and hashes in CaptureProbe.actual.out / CaptureReceipt.json.

Observed tiny enqueue times 1.157 ms on first and 37/19/25 µs on
later submissions in this single synthetic run. Not an FPS,
throughput, general latency, no-GPU-contention or production
recording performance guarantee. Existing render submit remains
synchronous; no full engine async/visible GUI/desktop capture,
codec/export/live transport, other GPU/OS, or released typed
provider qualification.
