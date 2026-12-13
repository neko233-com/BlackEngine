## ADDED Requirements

### Requirement: Author GLB nodes in Editor

The implementation SHALL load bounded GLB 2.0 geometry in pure Wang, identify each mesh and preserve references on guarded edits.

#### Scenario: Real project

- **WHEN** an artist opens a copied model project and an agent patches it
- **THEN** render real triangles, keep stable IDs, reject unsafe paths and indices, retain unrelated bytes and require explicit Live launch
