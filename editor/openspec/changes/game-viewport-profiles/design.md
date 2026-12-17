## Context
The native Windows WGL and D3D12 players render to the HWND client size. The editor hosts those windows; its own GL framebuffer does not contain those pixels.

## Decisions
Keep one in-memory profile per seat, independent of the lifecycle of its player. Default to Free Aspect and side by side. Resolve from the full pane every time, not from the previous fitted extent. Clip the largest rectangle with integer round-half-up and put the odd extra pixel at right/bottom. Use the same geometry function for native child position and editor chrome. Do not issue a window resize for unchanged geometry. Use a virtualized picker snapshot independent of the game document, and drop the picker if playback ends. Hide children while interacting with popups as in Layout. Never send transport messages to change a profile.

## Non-Goals
No promise of a fixed internal framebuffer, DPI, cutouts, OS or remote-device emulation. A device supplies only an aspect, and the project still controls how gameplay adapts. No cross-session preferences or asset edits.

The split workspace draws the lower game chrome using a translated 2D origin. The idle preview uses an independent camera and absolute GPU viewport before Scene renders, keeping Scene picks, zoom and gizmos separate. Live children match the same rectangle in parent client coordinates. The status strip and compact English/Chinese labels avoid repeating tutorial text. App settings and project documents are not display preferences. Window controls 10–16 are local to the Windows player; see the engine embedded-game-controls change.
