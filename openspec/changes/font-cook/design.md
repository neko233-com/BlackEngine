## Context
The existing 5x7 ASCII API is frozen. Full Noto Sans SC and Noto Serif SC static files and licenses live in the independent wang-gui/fonts source project.

## Goals / Non-Goals
Bake strict UTF-8 corpora on Windows using native desktop tooling offline. No installed family fallback, font modification, web service, platform runtime dependency, implicit file replacement or text execution. No kerning, shaping, emoji composition or variable font selection.

## Decisions
- Pin source and license digests. Read Unicode scalars, ignore CR/LF/TAB, optionally add all 95 printable ASCII. Always include space and '?'. Reject missing glyphs. Use the exact TTF by file URI for metrics and grayscale outline rasterization.
- BEF1 UTF-8 (no BOM, LF between lines, no trailing newline) begins with tab-separated BEF1, integer size, width, height, lineHeight, baseline, count. Then count rows in ascending scalar order: literal character, x, y, w, h, offsetX, offsetY, advance. Offsets are relative to line top. Empty glyph fields except character and advance are zero. The remaining height lines are lowercase hex, 2 digits per pixel, top-left origin, alpha 0..255.
- Bound size to 8..96 px, 2..16384 distinct glyphs, atlas dimensions to 4096, lineHeight/advance to 256, offsets to +/-256 and glyph bounds to 512. One pixel padding. Publish a fresh directory only after completing all files.

## Risks / Trade-offs
Hex doubles coverage bytes but can be read by both Wang backends. Host rasterization differences may affect antialiasing across OS versions. Do not treat the fingerprint as a signature.
