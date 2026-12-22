## ADDED Requirements

### Requirement: Standalone consumer tree

The exporter SHALL publish only the explicit package manifest, reachable production Wang modules, license files and approved explicit resources into a previously absent directory.

#### Scenario: Local Git dependency

- **WHEN** a fresh local Git repository is created using only the export and selected by tag in an isolated consumer
- **THEN** its cache contains no development files and its WBC module list contains the expected production modules

#### Scenario: Development reference

- **WHEN** a reachable file belongs to tests or examples, contains a test annotation, or a selected file leaves the approved package
- **THEN** the export fails without publishing or overwriting any existing tree

#### Scenario: Runtime data

- **WHEN** the caller requests a supported runtime resource
- **THEN** only that resource and the baseline source files enter the output and their bytes remain unchanged
