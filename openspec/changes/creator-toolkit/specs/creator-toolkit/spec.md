## ADDED Requirements

### Requirement: Layered art

The importer SHALL accept real PSD documents and produce human-readable prefab data consumable from Wang, with layer hierarchy, stable IDs, bounds, visibility and textures.

#### Scenario: Preserve useful work

- **WHEN** an artist edits one layer and later saves a broken document
- **THEN** regenerate the affected output without exposing a partial prefab, retain stable IDs, and reject the broken revision without losing the last good one

### Requirement: Vector branding

One validated offline SVG SHALL generate a set of PNG files and multi-resolution ICO for app branding. Invalid input MUST NOT overwrite a verified artifact.

#### Scenario: Platform icons

- **WHEN** building APK and Windows MSI
- **THEN** embed non-generic branded launcher icons in the package and installed app

### Requirement: Display and inspector tooling

The editor SHALL expose 1920×1080 landscape, portrait orientation, custom sizes and dated mobile and tablet profiles. The Wang editor library SHALL support extensible inspector rules and virtualized searchable option lists.

#### Scenario: Large selection

- **WHEN** filtering a large set of device or field options
- **THEN** show only matched visible rows, preserve stable selection independent of scroll position and permit targeted programmatic selection without a mouse

### Requirement: Pure Wang user interface

All implementation in the standalone wang-gui library MUST be Wang source, including the GPU backend, layout, widgets, event routing and text cache. BlackEngine-Editor SHALL import that library as a Wang package. Native system calls through Wang FFI are permitted, but a custom native shim, WebView, WPF, Rust or C++ GUI backend in either product is not. The independent project Hub is outside this library.

#### Scenario: Verify the dependency boundary

- **WHEN** a developer inspects the GUI sources, package dependencies and native build
- **THEN** the package has only Wang implementation units, delegates to system APIs without custom binary dependencies, and can be checked separately from the editor

#### Scenario: Independent desktop targets

- **WHEN** describing the GUI as available for a new operating system
- **THEN** require a pure Wang platform implementation, native build, actual GPU readback and input evidence on that system; do not extrapolate from Windows
