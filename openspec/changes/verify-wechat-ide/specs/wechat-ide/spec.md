## ADDED Requirements
### Requirement: Explicit WeChat IDE handoff
The utility SHALL validate local WeChat WebGPU packages and require an explicit request, matching export digest, configured AppID and successful IDE login before requesting open.
#### Scenario: Local export
- **WHEN** no AppID exists
- **THEN** preflight reports local-only and opening is refused without invoking the IDE
#### Scenario: Logical failure
- **WHEN** the CLI reports an error despite exit zero
- **THEN** the request fails without echoing private diagnostics or claiming a game ran
#### Scenario: Open acknowledged
- **WHEN** the IDE acknowledges an open request
- **THEN** the report distinguishes handoff from verified frames or publication
