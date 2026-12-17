## ADDED Requirements

### Requirement: Locked multi-window GUI
The editor SHALL consume the independent GUI release by tag and verified commit, without vendored runtime sources.

#### Scenario: Normal build
- **WHEN** the pinned package is installed
- **THEN** the desktop editor resolves its native GUI from the verified cache

#### Scenario: Recording
- **WHEN** an offline test stages a recording host
- **THEN** the dock module is available and native pointer capture cannot falsely report success

#### Scenario: Decoded material
- **WHEN** the native preview decoder uploads an image
- **THEN** the texture records its current WGL context and releases in that context

#### Scenario: Full HD smoke
- **WHEN** a 1920×1080 display loses client height to desktop chrome
- **THEN** the smoke process can capture a 1920×1080 borderless frame without changing normal startup or the display mode
