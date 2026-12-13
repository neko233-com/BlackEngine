## Context
A project player owns one UI thread, an input accumulator, its XAudio2 engine and a WGL or D3D12 presentation path. D3D12 recovery can retry one draw, while an occluded present is not a visible submission.

## Decisions
- Keep the existing WM_APP + 31, zero lParam and verified child/parent gate. Set explicit states instead of toggling on receipt, including on the linked observer. The Editor verifies PID/HWND before sending.
- Split pointer taps from keyboard taps. Drop queued keyboard cues and held keys only; do not change pad, pointer, clock or room state. Handle editor shortcuts first.
- Apply mute at the player's own XAudio2 mastering voice, including after voice recreation. Voices can progress silently. Never alter system volume.
- Record successful submissions on the same thread with steady-clock timestamps. Count the trailing one-second interval in a fixed ring sized above the 60 Hz host pacing limit. Count one success per recovered draw, not each attempt. No readback, wait or per-frame allocation.

## Risks / Trade-offs
FPS describes successful submissions, not scanout, GPU duration or game ticks. Old hosts reject unknown commands. The initial partial second is not extrapolated.

## Ownership
BlackEngine Windows platform emitters and transport documentation only. The sibling Editor owns menu state, polling, visual display and its own integration probes.
