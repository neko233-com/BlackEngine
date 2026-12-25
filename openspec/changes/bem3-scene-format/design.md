## Decisions

The 24-byte BEM3 header stores 32-bit chunk and triangle counts before the existing 21 header floats and optional 99 behavior floats, so chunk offsets are 4-byte aligned and the header floats keep BE2 order. Each chunk carries its own u32 triangle count followed by the exact same 33-float triangle records as BE2; decoders concatenate chunks into the existing Float32Array layout and run the same material/behavior/finite checks with a higher triangle cap.

Conversion copies validated BE2 header and triangle bytes directly to BEM3 chunks without re-encoding floats. Behavior presence is detected from the established `-16777216` marker at word 21. Limits are fixed at 1048576 triangles, 65536 chunks, 65536 triangles per chunk and 128 MiB total to bound browser memory.

## Risks / Trade-offs

BEM3 is not yet a signed hot-update kind or a native player format; WebGPU base scene loading and tests are implemented. Delivery via existing BE2 update streams works only where the host decoder accepts BEM3 magic; other hosts must be upgraded before receiving BEM3. Large scenes still upload as one VBO in the current WebGPU player (chunk decoding is validated, not streamed to GPU).
