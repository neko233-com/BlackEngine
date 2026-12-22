## ADDED Requirements

### Requirement: Windowless dependency report
A desktop runtime probe SHALL report platform library categories, missing symbols and actionable diagnostics separately from real context evidence. The default command MUST NOT create a window or a GL context.

#### Scenario: Missing library
- **WHEN** the selected backend cannot resolve a required platform or runtime symbol
- **THEN** the result names the missing dependency and distinguishes the appropriate recovery action

#### Scenario: Recoverable symbol lookup
- **WHEN** a library or symbol is missing and the table contains further dependencies
- **THEN** preflight releases any temporary library reference and continues checking the remaining entries without exiting

#### Scenario: No current context
- **WHEN** the library check succeeds but no graphics context is requested
- **THEN** the report explicitly records that context and readback were not tested

### Requirement: Linux display preflight
On Linux preflight SHALL distinguish missing or unreachable displays from connected displays without GLX, and close each connection it opens. A display check alone MUST NOT report an active GL context.

#### Scenario: Missing display or extension
- **WHEN** the required libraries are present but DISPLAY is absent or the connection fails
- **THEN** the report returns `display`
- **AND** a connected display lacking the extension instead returns `glx`

#### Scenario: Confirmed GLX session
- **WHEN** the X server advertises GLX during a status check
- **THEN** the report records `session=glx` while leaving context and pixel readback untested

### Requirement: Editor workspace startup
The editor SHALL check dependencies before creating the workspace window and inspect its active GL context before font initialization. Commands that only load or inspect project data MUST remain usable without this graphics path.

#### Scenario: Failed workspace preflight
- **WHEN** a required dependency or Linux display session is unavailable
- **THEN** the editor reports the diagnostic before opening a workspace window

#### Scenario: Unusable window context
- **WHEN** window activation or context inspection fails
- **THEN** the editor shuts down the window and reports the failure before starting workspace rendering

#### Scenario: Project-only operation
- **WHEN** an installed startup check or an Agent project command completes without entering the workspace
- **THEN** the command does not require display or graphics context checks

### Requirement: Context evidence
Opt-in context checks SHALL reject absent, obsolete or recognized software renderers. Only an actual context and matching pixel readback may report the standalone context test as passed.

#### Scenario: Offscreen readback
- **WHEN** the macOS host provides an accelerated legacy context
- **THEN** the probe reports the renderer, GL version and verified RGBA8 round trip, then releases its resources and restores the previous context

#### Scenario: Unsupported host
- **WHEN** a standalone context test cannot be performed on that host
- **THEN** the probe explicitly reports unavailability without falling back to a different renderer

### Requirement: Scoped offscreen context
The engine SHALL expose an opt-in, windowless CGL owner for use with caller-supplied framebuffer targets. The owner MUST restore the previous current context and reject out-of-order release.

#### Scenario: Closing twice
- **WHEN** the active owner closes successfully and receives another close request
- **THEN** the second request succeeds without attempting to delete the context twice
