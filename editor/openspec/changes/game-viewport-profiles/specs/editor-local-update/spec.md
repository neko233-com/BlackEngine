## ADDED Requirements
### Requirement: Authorized local editor upgrade
After a feature group is tested and packaged, an explicitly authorized local upgrade SHALL verify its MSI and existing shortcut, request a normal exit of the matching installed editor only, install the package, and reopen the same project maximized.
#### Scenario: Existing deployment
- **WHEN** the local package matches the proof and the only old editor is idle or in an authorized local Play session
- **THEN** use the normal editor shutdown path, check installation and executable digests and verify the responsive maximized window launched from the registered shortcut
#### Scenario: Changes pending
- **WHEN** normal close is disabled, an unrelated child task is present or window identity is not verified
- **THEN** stop before replacing the installed editor, without killing it or accepting a prompt
#### Scenario: Same product
- **WHEN** the identical MSI product is already installed
- **THEN** verify the existing installation rather than stopping the editor to reinstall it
