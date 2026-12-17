## ADDED Requirements

### Requirement: Responsive preset metrics
The editor SHALL derive adaptive workspace sizes from current client dimensions without changing stored snapshots.

#### Scenario: Initial split
- **WHEN** a 3840×2088 client opens without saved settings or resets its layout
- **THEN** it uses 2 by 3 with Scene and Game equally tall in a 1668 px column and Hierarchy, Project, Inspector widths of 758, 548 and 856 pixels, plus ten pixels of dividers

#### Scenario: Tabbed layout
- **WHEN** the author chooses Default at 3840×2088
- **THEN** Hierarchy and Inspector are 722 and 900 pixels wide and the bottom allocation is 790 pixels

#### Scenario: User override
- **WHEN** a divider is dragged, restored or resized
- **THEN** explicit requests override auto sizing, the same minimums constrain drag and draw, and existing BEL1/BEL2 snapshots remain readable without resize drift

#### Scenario: Layout name
- **WHEN** the current frame matches a preset or contains personal dimensions
- **THEN** expose its preset name or Custom without changing the book
