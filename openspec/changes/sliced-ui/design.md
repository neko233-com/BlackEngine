## Context

Support human review workflows without editor-specific player dependencies.

## Decisions

Represent borders in source pixels and emit bounded source/destination rectangles in row-major order. Clip partial tiles and scale opposing borders down when required.

For software UI, consume the existing geometry without an Editor dependency. Use pixel centers, clamp samples to each source rectangle, premultiply interpolation weights by separate alpha coverage and blend into the RGB target. Clip after slicing to keep the original sampling phase. Neither sprite file I/O nor a GPU implementation is implied.
