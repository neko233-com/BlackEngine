## Context

The sample uses a fixed-function OpenGL GUI renderer. Its public region API renders in the current context.

## Goals / Non-Goals

Allow independent portrait PNG frames using the actual target pixel grid. No scaling a captured window, animated encoder or additional GUI host.

## Decisions

Use an RGBA8 color attachment, depth buffer and a bounded native readback. Leave GUI dimensions unchanged. Override the OpenGL viewport and matrix after gui.begin and pass explicit dimensions to the draw code. Avoid host-relative clipping during rendering. Drain batches with the public clip call before readback. Restore the framebuffer, matrix stacks and pixel state before saving opaque RGBA8 PNG. Reuse one PNG byte array for same-sized sequences with one stored DEFLATE block per scanline.

## Risks / Trade-offs

Requires GL framebuffer support. Reject invalid geometry, unavailable functions and incomplete framebuffers explicitly. Avoid per-channel object collections. Only HD and 4K are scheduled for hardware testing.

The live path uses a persistent RGBA8 texture with a depth renderbuffer. Submit draws at source resolution, then present a textured quad in the same destination rectangle used for input. Generate the mip chain before enabling trilinear minification. At native size or larger select linear base-level sampling. Only the probe requests backbuffer readback.
