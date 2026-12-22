## ADDED Requirements

### Requirement: Host-native desktop staging
The engine SHALL plan a desktop install without executing applications, then stage only on the matching host from explicit locked and native inputs.

#### Scenario: Prebuilt editor with private tools
- **WHEN** an author stages Core on the matching host
- **THEN** Editor, DesktopRuntimeProbe, Pet, fonts, an offline Wang and GUI bundle, and a usable Demo3D seed are present
- **AND** source tests, external models and previous build products are absent

#### Scenario: Incomplete or changed package
- **WHEN** a staged member changes, disappears, or an unexpected member appears
- **THEN** verification fails before running any installed application

#### Scenario: Compiler changes while staging
- **WHEN** the compiler digest at the end of staging or the bundled compiler digest differs from the selected input digest at the start
- **THEN** the host SHALL fail before moving the temporary installation to the release directory

#### Scenario: Windows plan
- **WHEN** a user selects either the ZIP or the per-user MSI
- **THEN** both use the same Full desktop layout and the MSI shortcut targets the native editor without a shell

### Requirement: Optional native authoring components
A desktop plan SHALL declare the selected model and download components explicitly. Installed programs SHALL use verified local applications without building tools from a sibling language checkout.

#### Scenario: Model Studio and downloader requested
- **WHEN** a matching-host plan includes both model and download support
- **THEN** it selects Model, MmdInspect and WangFetch along with their command hosts
- **AND** it excludes user models, credentials, test trees and downloader build caches

#### Scenario: Installed client with no external tools
- **WHEN** the download client is selected from an installation without a compiler or Git executable on the process search path
- **THEN** the host verifies the local WangFetch application before use
- **AND** a missing or changed declared application fails without falling back to a developer checkout

### Requirement: Private first project
The installed editor SHALL derive its installation from the executable and keep writable project state outside that installation.

#### Scenario: Existing user work
- **WHEN** the editor opens without explicit project arguments
- **THEN** it seeds a missing private Demo3D from the reviewed installed files or reuses its valid, marked private copy
- **AND** an unmarked or damaged destination fails without overwriting user files

### Requirement: Explicit profile defaults
Core SHALL omit model tools and the downloader by default. Full SHALL include both by default. Either profile SHALL honor explicit overrides and include the shared asset GUID and GUID map tools.

#### Scenario: Full with both components disabled
- **WHEN** a plan explicitly sets both options to false
- **THEN** Reef and Dungeon remain selected and the plan excludes Model, MmdInspect and WangFetch

#### Scenario: Core with both components enabled
- **WHEN** a Core plan explicitly enables both options
- **THEN** it selects all three optional binaries without adding Reef or Dungeon

### Requirement: Isolated first-run evidence
A host-native Full readiness check SHALL separate staging prerequisites from installed tools, use temporary user storage, and verify the distribution digest again after use.

#### Scenario: Consumer has no development tools on PATH
- **WHEN** the check runs against a staged Full tree with an empty consumer tool search path
- **THEN** the first editor startup check creates a private Demo3D, the next reuses it and offline toolchain verification matches the staged compiler
- **AND** the prebuilt downloader materializes two unique local test libraries from three references and verifies the reused files without additional requests
- **AND** test trees and repository metadata are absent from the consumed libraries

#### Scenario: Explicit graphics and model checks
- **WHEN** the caller selects a graphics context and a local character for readiness checks
- **THEN** the installed probe verifies RGBA8 readback and the prebuilt viewer checks the model without adding any user file to the installation

#### Scenario: Portable agent works before local toolchain setup
- **WHEN** a user runs `be agent tools` and a Prefab batch on Full without Git, Wang or a source checkout
- **THEN** the verified native program discovers the tools, composes the objects, undoes and redoes the batch in order
- **AND** a new process starts with a fresh scene
- **AND** missing binaries or application records fail with a diagnostic before any development source can run
