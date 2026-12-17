## Context
Keep the native GUI, existing layout, IDs and keyboard routing. The search popup shares the existing index and scroll model.

## Decisions
Keep translation at the call site using explicitly paired labels. No substitution on user data, log output or protocol values. Store the manually selected locale under LOCALAPPDATA, independently from each project, with an English fallback and session-only selection on write failure. No OS language lookup.

## Risks
English strings may clip; use concise phrases, tighter toolbar padding and check native renders. Preserve warning contrast and the explicit code trust gate.
