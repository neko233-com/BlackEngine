## ADDED Requirements

### Requirement: Read art as data only
The CLI SHALL inspect a single portable file or a bounded gzip tar Unity package without executing package code or writing any output based on archive paths.

#### Scenario: Mixed assets
- **WHEN** a Unity package contains valid GLB, FBX, C# and DLL members
- **THEN** staging produces one GLB catalog entry, one separate FBX source and two skipped paths in the report

#### Scenario: Artist texture
- **WHEN** the package contains a supported truecolor or grayscale TGA within the raster budget
- **THEN** staging keeps the TGA and records a top-left RGBA8 PNG in the library under the same ID with a separate decoded pixel digest

#### Scenario: Invalid archive
- **WHEN** a package contains a link, a traversal path, a duplicate identity, truncated data or an invalid checksum
- **THEN** the operation fails without publishing a stage or replacing a project index

### Requirement: Reuse the project asset library
The importer SHALL use the existing art group catalog and WAL1 index for supported portable content and keep source-only entries out of that index.

#### Scenario: Portable export
- **WHEN** a valid standalone GLB is imported twice under the same name
- **THEN** the library can read the original bytes under main and reuse the existing object

#### Scenario: Engine-specific data
- **WHEN** an Unreal uasset or umap is supplied
- **THEN** the CLI reports that a portable export from Unreal Editor is required
