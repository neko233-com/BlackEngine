## ADDED Requirements

### Requirement: Reproducible editor source
The installer SHALL contain the existing native editor executable, matching Editor and wang-gui package sources, version metadata and SHA-256 digests.

#### Scenario: Stale binary
- **WHEN** a staged native rebuild differs from the release executable
- **THEN** packaging stops without replacing the executable or publishing a new MSI

#### Scenario: Offline inspection
- **WHEN** the MSI is built
- **THEN** the tool verifies the unpacked cabinet against staged hashes without running the installer

### Requirement: Per-user editor launch
The installer SHALL register a BlackEngine-Editor shortcut using explicit absolute project and engine arguments without executing project code or setting up automatic logon tasks.

#### Scenario: Explicit paths
- **WHEN** the user supplies trusted project and engine roots at installation
- **THEN** the user-scoped shortcut passes both as individually quoted arguments to the installed editor

### Requirement: Private desktop fonts
The MSI SHALL ship the BlackEngine Sans and BlackEngine Serif naming derivatives of Noto Sans SC and Noto Serif SC with their individual OFL notices under fonts/ beside the executable. It SHALL verify each digest without registering fonts system-wide.

#### Scenario: Private font deployment
- **WHEN** packaging and validating the installed application
- **THEN** two TTF files and both licenses are required, included in the release index, and bound to this application's installation folder