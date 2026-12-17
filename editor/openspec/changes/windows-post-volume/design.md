## Decisions
assets/post.json is optional, strict, be.post/1 with enabled and all eight VolumeParams fields. Disabled/missing builds retain their normal pipeline. Compile enabled values into the Windows shaders, applying bloom, tonemap, brightness/contrast, saturation and vignette before readback. The Frame Debugger can show before and after.
## Ownership
Settings lane owns storage, panel and model tests. Integration owns event wiring and smoke checks.
