## Why

Teams need to insert, reorder and remove passes without forking the default frame. Visibility decisions and temporal history must remain valid when the camera or resources change.

## What Changes

Add opt-in Wang RenderGraph and scriptable render pipeline packages, conservative hardware occlusion queries and motion-aware spatial and temporal post processing. Preserve existing renderers and measure the active backend.

## Capabilities

### New Capabilities

- `modular-render-pipeline` covers the optional renderer packages, pass contract, strict tests and a bounded desktop renderer example.

## Impact

RenderGraph schedules the frame and exposes a renderer interface. SRP binds registered host operations to data. Occlusion and PostFX handle temporal visibility and image history separately. The existing Tidal Garden example brings these packages together with probe lighting and moving vegetation. Other players retain their current rendering paths.
