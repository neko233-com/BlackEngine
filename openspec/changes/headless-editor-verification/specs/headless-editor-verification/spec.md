## ADDED Requirements

### Requirement: Unattended verification
The Editor SHALL offer a headless unit runner that never invokes desktop probes, project generators, players or installers.

#### Scenario: Run the approved selection
- **WHEN** the runner starts with no parameters or the full-suite switch
- **THEN** it tests only reviewed unit files on the interpreter and native backends, saves logs under build and emits one compact JSON summary

#### Scenario: Incomplete verification
- **WHEN** a result is missing, empty, skipped, unsupported, failed or inconsistent, or the full set includes an unreviewed test file
- **THEN** the command returns a nonzero exit status and reports failure

### Requirement: Foreground permission
Focus-sensitive test launchers SHALL refuse unattended execution before creating a project or window.

#### Scenario: Drag probe without permission
- **WHEN** the explicit foreground switch or manual acknowledgment is missing
- **THEN** the launcher stops before invoking the compiler or touching the desktop
