## ADDED Requirements
### Requirement: Application-bound updates
For game projects each publisher and update consumer SHALL include the locally selected application ID in the signature input for BE1, BE2, BE3, BE4 and BE5. Applications MUST NOT silently retry validation with the unbound protocol.
#### Scenario: Misrouted signed bytes
- **WHEN** a correctly signed newer release for another game or an unscoped sample arrives under the same key
- **THEN** no accepted resource or version floor changes
- **AND** the next valid scoped release remains installable
#### Scenario: Local release
- **WHEN** the same project is upgraded without changing the application ID
- **THEN** the client revalidates cached manifests with that ID and can use matching content offline
#### Scenario: Publish over a foreign head
- **WHEN** the selected channel already has a release for a different application
- **THEN** publication fails without replacing its head
#### Scenario: Non-project sample
- **WHEN** an engine-only scene is built outside any game project
- **THEN** the unscoped sample protocol works and a project signature is rejected
