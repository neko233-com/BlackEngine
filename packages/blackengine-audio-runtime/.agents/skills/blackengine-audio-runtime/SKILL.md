---
name: blackengine-audio-runtime
description: Use the stock BlackEngine PCM owner and native-rate Hi-Res Q31 paths, with explicit bounded caller buffers. No physical audio access.
---

Read package README and root AGENTS first. Prefer same single stock AudioSystem/Mixer/ClipIngress owner; no alternate mixer, native device, implicit resampling or language-domain builtin. Use exact qualified Wang toolchain and declared BlackEngine compatibility. Existing Q15 and detached Hi-Res Render contracts remain stable. For RenderInto, caller owns and serializes a reusable byte buffer, selects aligned bounded frame window, checks success before consumption; invalid geometry has no output or playback effect. The private preallocated scratch and checked Binary.copy path are required; no raw borrowed destination writes. The existing mixer and intermediate scratch remain, so no realtime/allocation-free claim without measurement. Use only tiny synthetic Q31 fixtures; do not access speakers, microphones, device permissions, or user data. Run only affected tests first, preserve earlier receipts, use Kiri for applicable cross-platform verification and clean only owned scratch.
