## Context

Registration executes a trusted Wang entry that emits tab-delimited rows. The editor reads the resulting bounded snapshot independently of script execution.

## Decisions

- Extend BEUI1 with an explicit Dropdown action and group:<id> zone instead of introducing executable paths, nested menus or a second manifest.
- Count each header and child toward the same 128-row budget. Track prior dropdown IDs and their child counts using exact identifiers. A following child may be separated by other commands; write rows in source order.
- Validate every row and all group counts before atomically replacing the snapshot. Treat actual Run dispatch as a separate user request, not a consequence of publishing a group.

## Risks

Editors without group support will reject the new rows. Use a matching Editor build or re-register ordinary buttons. This does not sandbox trusted Wang programs.
