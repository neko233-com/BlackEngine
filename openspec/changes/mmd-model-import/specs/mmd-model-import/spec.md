## ADDED Requirements

### Requirement: Inspect MMD assets without executing imported content

The engine SHALL accept bounded PMX and PMD geometry through a standalone data library, expose it to the native editor, and reject malformed input before publishing asset metadata.

#### Scenario: Inspect and prepare a two-bone mesh

- **WHEN** an original two-bone model with indexed triangles is selected
- **THEN** its preview and runtime retain the same surface orientation, material span and rig mapping

#### Scenario: Invalid data

- **WHEN** the file is truncated or a required reference is out of range
- **THEN** the importer reports the failure and cannot replace a valid imported asset with partial data

### Requirement: Preview bound bone motion independently of scene baking

The Inspector SHALL play a bounded, explicitly associated local VMD using the shared pose representation, leaving the original asset and scene unchanged. Imported filenames SHALL NOT grant access to arbitrary paths.

#### Scenario: A sidecar becomes invalid

- **WHEN** the motion is removed, malformed, references conflicting bones or requires an unsupported deformation
- **THEN** the Inspector stops using the previous motion, restores a valid bind pose when possible and displays a reason for invalid input

#### Scenario: No matching motion

- **WHEN** the selected PMX or PMD has no matching sibling with the same stem and a `.vmd` extension
- **THEN** the Inspector displays its bind pose without generating an idle or reading a motion named by the model

#### Scenario: Static scene limits

- **WHEN** a PMX or PMD is applied to an editable scene by GUID
- **THEN** the viewport and static bake retain bind geometry and the scene node color, without transferring Inspector playback or diffuse maps
- **AND** the 16 MiB file and 65,536 vertex and triangle limits apply independently of the Inspector's 262,144 vertex and triangle limits

#### Scenario: A scene asset moves

- **WHEN** a model and its GUID sidecar change directories
- **THEN** the static scene cooker reads the new location, preserves the source identity and produces identical geometry

#### Scenario: An animated material seam

- **WHEN** two adjacent materials share a vertex in the model source
- **THEN** runtime vertices split at the seam and the Inspector preserves the two diffuse colors across pose changes

### Requirement: Publish only complete diffuse groups

The Inspector SHALL keep the current pose and the last usable diffuse group when replacing images for the same model fails.

#### Scenario: Incomplete edit

- **WHEN** one changed image decodes and another in the same group fails
- **THEN** neither replaces any part of the previous complete group
- **AND** a diagnostic identifies the failure so that the user can repair and retry

#### Scenario: Successful edit

- **WHEN** the complete replacement group passes validation
- **THEN** the lit preview uses the new diffuse maps and the diagnostic wireframe and normal views retain their original colors
