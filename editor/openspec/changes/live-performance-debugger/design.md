## Context
Default layout is 2 by 3 with one Scene and one Game. The native player renders in a separate child process. Do not sample the editor's own repaint loop.
## Goals / Non-Goals
Inspect actual CPU wall times and render submissions in the active player. No GPU execution time claims, GPU replay, dual capture or remote capture.
## Decisions
- Read the versioned PID-scoped mapping defined by windows-performance-stream. Cross-check header and every sequence before and after copying. Bound history to 256, reject invalid samples and detach on stop. No message wait or per-frame IO.
- The dock holds a frozen local copy on selection, navigates past frames, and resumes at the live tail. Keep stopped data until next session. No editor action changes simulation speed, game input, saved settings or projects.
- Player owner: live_producer; panel: live_panel; integration probe: live_probe; stream, workspace, tests and installation: parent.
## Risks / Trade-offs
Use 64-bit aligned loads in x64, finite retries on subsequent polls, and a visible unavailable state for older engines. Display microsecond measurements as CPU times. Missing memory is not zero consumption.
