## ADDED Requirements

### Requirement: Pass scheduling

The graph SHALL validate dependencies, order all required passes and skip unused branches before allocating transient slots.

#### Scenario: A branch is disconnected

- **WHEN** an output no longer depends on a pass with no external side effects
- **THEN** the pass is absent from the active plan and its unused attachments allocate no slots

### Requirement: Safe edits

Pipeline configuration SHALL preserve the last valid plan when a replacement contains an invalid reference, cycle, invalid descriptor or overlapping writer.

#### Scenario: An edit creates a cycle

- **WHEN** an author applies a cycle to a running plan
- **THEN** the diagnostic names a conflicting pass and subsequent frames can still run the earlier plan

### Requirement: Custom rendering

A caller SHALL be able to implement custom passes and observe explicit submission failure, including the resource release boundary.

#### Scenario: The host reports a pass failure

- **WHEN** a custom pass rejects execution
- **THEN** later passes do not run and temporary resources are retired once

### Requirement: Visibility and history

The renderer SHALL avoid stale suppression after camera or scene changes and reject unusable temporal history.

#### Scenario: A camera cuts to a newly visible object

- **WHEN** query results and motion history refer to an earlier view
- **THEN** the object is drawn and the new color initializes the history
