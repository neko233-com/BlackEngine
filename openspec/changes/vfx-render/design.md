## Decisions
Accept one homogeneous seven-word stream per preparation. Check bounds before mutation, reject invalid cameras for world passes. Use the engine's right-handed camera and projected diameter at center depth. Canvas coordinates already point down, so only translate by the anchor. Clip to half-open pixel rectangles, keep source order on ties and reuse high-water buffers. Composite in caller-controlled pass order; do not silently infer depth occlusion or mutate simulation state.

## Verification
Exercise the software image implementation with interpreter and native tests. A separate native GPU probe submits the same ordered quads to WGL, checks actual framebuffer output, toggles Canvas and rolls back to replay the same tick. Driver-specific image comparisons are local, not cross-device hashes.
