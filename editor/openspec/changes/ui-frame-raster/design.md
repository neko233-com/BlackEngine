## Context

Wang GUI uses client coordinates, opaque label textures of height 24, an OpenGL scissor, and private BlackEngine font families.

## Goals / Non-Goals

Retain coordinates, clipping, paint order and frame size. Do not execute project code or reproduce native child windows, textures, 3D GPU passes or pointer capture.

## Decisions

From the Editor root use `pwsh -NoProfile -File tools/render-ui-frame.ps1 -Trace build/frame.tsv -Output build/frame.png`. Use an existing output directory and a fresh filename. Input is UTF-8, one command per line, tab-separated; coordinates already include panel origin. RGB is decimal 0..16777215. The final text field may contain tabs, never line breaks.

- `size width height` (first line only, maximum 8192 by 8192, up to 36 megapixels)
- `box x y width height rgb`, `tri x y ax ay bx by rgb`, `line x y ax ay rgb`
- `clip x y width height` replaces the scissor; width zero resets it.
- `font family pixels` selects BlackEngine Sans or BlackEngine Serif at 14 or 16 pixels. Default Sans 14.
- `text x y width height foreground background value` paints an opaque, clipped, vertically centered single-line label.

## Risks / Trade-offs

GDI+ font metrics, ellipses, edge rules and hinting can differ from the production GDI glyph textures and OpenGL. This replay is layout evidence only. Native rendering, real input and GPU behavior require separate checks.
