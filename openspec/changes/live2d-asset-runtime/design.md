## Context

Use the published Live2D CubismSpecs schemas for model3.json, exp3.json and motion3.json. Keep the independent data layer and its fixtures in packages/BlackEngine-Live2D. The project inspector lives in the engine and consumes this data layer.

## Decisions

- Scan bounded JSON before decoding. Reject ambiguous keys, unsupported versions, unsafe references, inconsistent curve counts, invalid types and nonmonotone authored times. Compile segment objects once.
- Resolve names relative to the model file, with caller-supplied inventory and exact spelling. The package performs no file or network I/O. The host validates regular files, filesystem boundaries and physical links.
- Motion time is presentation time supplied by the caller. Clamp a one-shot motion and wrap a loop at its authored duration. Use monotone time inversion for cubic curves and separate model, part and parameter channels.
- Apply expression weight to the difference between the incoming value and the fully blended result. The caller supplies the base pose and weight for each frame.
- Publish a replacement only after all its validation succeeds. Reuse sampled value maps. Do not allocate a new pose per frame, infer parameter limits or execute event text.
- Run the cached native tool from the selected project with its filesystem root set there. Validate the project marker and the model first. The host verifies exact spelling and rejects links in every declared path before the inspector rechecks the model digest and opens sidecars. Check file lengths and modification times again after sampling. This protects against ordinary stale edits and does not grant permission for remote or untrusted code execution.
- Decode bounded PNG textures, validate PCM16 WAVE audio, recognize compressed audio signatures only and check that auxiliary JSON files are objects. The inspector only checks the existence and size of the opaque model binary. No project metadata is created.

## Risks

This subset cannot promise parity with a Cubism playback controller, the proprietary Core, a specific renderer or an exported application's performance. Test with original small data in VM and native and keep limitations explicit.
