## Context
The engine exposes live-graph.ps1 -Launch -WatchCode. Saving source runs trusted native code.
## Goals / Non-Goals
Require two different click targets and expose compiler/player acknowledgements. No project hooks on open, remote deployment, changes to GUI library or project source edits from the shipping editor.
## Decisions
Reuse project validation, process job ownership and console. Keep confirmation in memory only, invalidated by cancel or another action. No command string from project data.
## Risks / Trade-offs
Trusted code may crash or hang the preview. An incompatible layout requires a restart.
