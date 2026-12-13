## Context

Keep the engine and editor logic in Wang. Native platform-specific packaging and build-time importers may use pwsh and locked Node packages. No browser or plugin dependency in native players.

## Goals / Non-Goals

Agent-editable compact asset specifications, small incremental changes, desktop/mobile/tablet preview dimensions and authentic native output. A viewport profile does not emulate the OS or its exact hardware. A scoped PSD importer must reject or report unsupported features instead of implying full Photoshop fidelity.

## Decisions

- PSD lane owns tools/psd/, tools/import-psd.ps1, docs/psd.md, src/editor/psd_prefab.wang and tests/psd_prefab.test.wang. Provide reusable parser and importer, stable hierarchy and layer images, explicit limits and real Wang consumer. Test real PSD input, repeated runs and malformed documents.
- Engine lane owns SVG import and platform icon packaging. Agent-authored square self-contained vectors generate multi-resolution PNG and ICO through the native resvg renderer offline after dependency setup. Reject unsafe external resources. Default engine logo and explicit project override. No vector renderer required inside the runtime.
- Display width/height are actual integer pixels (240..8192), default 1920x1080, portrait by swapping. Keep native rendering sharp at actual drawable size. Device catalog templates/devices.json lists short edge, long edge, manufacturer, model, kind and release year. Editor uses searchable virtual results, no eager widget per item.
- Inspector metadata and field validation belong in the BlackEngine Wang editor library. Separate declarative field rules and search/filter state from GPU drawing. Cross-platform goal, Windows proof is not evidence for macOS or Linux.

## Risks / Trade-offs

Unsupported device, PSD and SVG features must be explicit. Legacy demos have their own low-resolution pixel-art raster. Do not label integer/nearest scaling as a higher-resolution game engine framebuffer.
