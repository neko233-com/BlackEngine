## Decisions

A breadth-first octree shares lattice probes between cells. A split publishes all eight children together. Six signed axes hold RGB day and night irradiance. Squared normal components weight the matching axes. Static box visibility checks apply both to emitters and to interpolated probes. A coloured box can emit one approximate diffuse bounce from each face centre.

Input and output are separated. The baker constructs a candidate grid, then replaces the previous grid only after validating that usable probes remain. A text load stages both its input and grid. Each query traverses the tree and up to eight probe corners without allocation.

## Risks / Trade-offs

Thin surfaces use a closed box test, so the shading point needs an outward bias. Six axes smooth directional lighting and coarse/fine cell boundaries can show transitions. The package excludes high-order harmonics, mesh ray tracing, GPU streaming and arbitrary light transport.
