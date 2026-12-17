## Decisions
assets/post.json is optional, strict, be.post/1 with enabled and all eight VolumeParams fields. Disabled/missing builds retain their normal pipeline. Compile enabled values into the Windows shaders, applying bloom, tonemap, brightness/contrast, saturation and vignette before readback. The Frame Debugger can show before and after.
## Ownership
Independent WGL/D3D12 lanes own render state and resource lifetimes. Integration owns configuration, shaders, packaging, telemetry and readbacks.
