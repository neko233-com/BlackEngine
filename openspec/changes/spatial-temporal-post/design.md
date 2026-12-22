## Context

The native compatibility renderer accepts full-screen GLSL 1.20 fragments, sampler2D inputs and vec4 uniforms. History needs its own attachment because writing to a sampled texture is undefined.

## Goals / Non-Goals

Provide a reusable pass with independent spatial and temporal controls, explicit bypass and a CPU pixel oracle. This scope excludes velocity generation, projection jitter generation, automatic exposure compensation, transparent layer composition and platform-specific bindings.

## Decisions

- Pack normalized linear depth in alpha alongside linear RGB, preserving the current center depth in the output. This keeps each history buffer to one texture. Hosts composite UI afterwards.
- Use a 3×3 bilateral filter for spatial smoothing. Reuse the depth-compatible neighborhood for the per-channel temporal bounds. Apply the bounds even with spatial strength at zero.
- Reproject in bottom-left UV space. Fetch four unfiltered history samples, reject depth mismatches individually and renormalize the weights before clipping to current bounds. Filtering color and depth in hardware before validation could blend unrelated surfaces.
- Reuse state, images and a mutable output pixel. Explicit begin and commit separate continuity decisions from a successful render and swap.
- Keep the normalized CPU setter and add a linear setter for nonnegative RGB up to 65504. A host can carry the projected previous depth in motion B alongside signed velocity RG. The old center depth still comes from history A. An invalid projected depth suppresses reuse for the current sample.
- Keep edge smoothing independent of temporal history. Compare the sign and magnitude of luminance differences on both axes. Preserve straight edges and the center alpha. Model Studio applies this pass to its tone-mapped view.

## Risks / Trade-offs

Large depth tolerances can leak across silhouettes and very small tolerances can exclude useful samples. Large color ranges in a neighborhood can weaken the clamp. A shared translation cannot describe arbitrary camera parallax or object movement. Real GPU sampling and precision require separate readback.
