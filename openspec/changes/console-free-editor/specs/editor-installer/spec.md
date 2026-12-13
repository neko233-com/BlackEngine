## ADDED Requirements
### Requirement: Console-free Editor startup
Windows x64 Editor releases SHALL be native WindowsGui executables, including the MSI payload and staged source reproduction. Neither direct startup nor Hub handoff shall require a console or suppress the actual GPU window.
#### Scenario: Direct launch
- **WHEN** the unmodified release starts on a disposable project without a no-window creation flag
- **THEN** its PE header selects WindowsGui and the owned maximized GPU window opens and closes normally
#### Scenario: Packaging
- **WHEN** a console build or stale binary is offered as the desktop release
- **THEN** packaging rejects it before publishing a new MSI
