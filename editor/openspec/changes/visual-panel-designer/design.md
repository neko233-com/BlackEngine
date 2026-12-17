## Context

The F9 runtime already resolves project CSS and uses a restricted data manifest. The designer shares both. Individual sessions hold their draft and a separate grid with the same workspace readings.

## Goals / Non-Goals

Support editing bilingual panels without starting a player. Keep project scripts, custom shaders, arbitrary device access and arbitrary storage paths outside this format.

## Decisions

- Share the parser and command vocabulary. Validate a candidate before publishing it to the draft. History stores up to 64 revisions with selection. A preset creates one revision.
- Render the preview with selection-only hit targets and separate layout storage. Capture starts on a grip and releases on cancellation, resize, loss of focus or mouse up.
- Compare the previous file under a project lock and flush a unique sibling before renaming it. Disallow redirection and multi-link files. Use create-only semantics for projects without a manifest.
- Bind numeric values from the selected F8 report block. Missing data renders as a dash. No microphone input, PCM data or network operation is available to a panel.

## Risks / Trade-offs

Non-cooperating writers can still race the final handle close and rename. A conflict retains the draft for manual reconciliation. Native desktop IME, high DPI, window shutdown and actual audio devices require separate verification with the private GUI.
