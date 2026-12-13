## Context
The split pane at Full HD is roughly 830 pixels wide. Existing layouts permit a 552-pixel Scene column independently of the minimum client size.
## Goals / Non-Goals
Keep all click targets, existing IDs and actions. Do not advertise unsupported Rect/combined tools or pivot controls.
## Decisions
Keep one layout authority for hit testing and visuals. Use small vector primitives instead of copying external icons or depending on installed fonts. Numeric labels keep priority in a narrow column. Use existing snap choices and step bounds.
## Risks / Trade-offs
Hover, pointer capture and actual antialiasing depend on the backend; headless actions do not establish GPU visual parity.
