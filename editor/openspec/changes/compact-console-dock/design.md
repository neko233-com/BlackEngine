## Decisions
Keep existing hit IDs, event handling and the bounded log buffer. Use additional toolbar rows at narrower widths instead of overlapping or removing actions. Derive list and detail positions from the same toolbar height. Let wang-gui translate hits and rendering once.

## Trade-offs
Narrow panels fit fewer logs per page. Hide detail if there is insufficient room for both one message row and the detail header and body.
