## Decisions

Tier ids 0..3 and names `low/medium/high/ultra` are stable API; labels `低/中/高/极致` are presentation helpers. Presets return fresh objects and are validated by `ValidSettings`. The score is a fixed weighted sum of clamped inputs (CPU 200, memory 150, GPU 450, VRAM 150, storage 50) so identical device input always yields the same 0..1000 score. Thresholds 200/450/700 map to Low/Medium/High/Ultra; 4K panels pull sub-700 scores down one tier.

Overrides are a typed-by-key integer map. `Set` rejects unknown keys and out-of-range values without changing the map. `ApplyOverrides` copies the base, applies keys, then validates the combined result (for example VSM on with zero pages fails) and returns the original base on failure. VSM fields are part of the settings so quality and shadow-page planning share one source of truth.

## Risks / Trade-offs

`gpu_score` is supplied by the host rather than measured here; a poor benchmark score produces a correspondingly low recommendation. Overrides are flat integer keys, not nested per-subsystem config, and there is no named custom-tier registry yet. The module does not apply settings to renderers or persist them.
