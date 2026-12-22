## Design

The library owns binary validation and exposes left-handed positions, weights, indices, material ranges and bone parents. One engine coordinate convention maps Z and triangle winding. The editor reuses MeshData and MeshRaster. The renderer consumes the existing skinned asset type and upload plan. Paths embedded in files never authorize filesystem access. Tests use original generated data. Each entry reports what it actually consumed.

## Ownership

`packages/wang-mmd` is dependency-free. `src/render/MmdSpace.wang` and `MmdSkin.wang` handle engine conversion. The editor and Agent CLI own their adapters. No editor or window code enters the parser.
