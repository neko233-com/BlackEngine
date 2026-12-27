# Cinematic lessons

- [Atrium Reveal](atrium-reveal/README.md) uses an obstruction and a sideways camera move to reveal the subject.
- [Checkpoint Dialogue](checkpoint-dialogue/README.md) uses the line of action to match eyelines across hard cuts.
- [Signal Pursuit](signal-pursuit/README.md) uses timed actor movement and an overlap to enter first-person framing.

Each `main.cinematic.json` references its sibling `main.film-scene.json`. Scene files use `be.cinematic-scene/1` and contain procedural shapes in a right-handed world with Y up. The supported shapes are a unit box, a square pyramid with unit base and height, and a unit plane in the XZ plane. Position and scale use metres, rotation uses degrees around X, Y and Z, and color values are RGB24 integers. `ambient` sets the fill intensity. An optional `light` sets the direction, RGB24 color and intensity of the directional light. `clearColor` sets the background.

Objects can have `motion` keys containing `atMs` and `position`. These are absolute timeline milliseconds and world-space positions. Each moving object starts with a zero-time key matching its authored position. It moves linearly between keys and holds the last position. Camera key times are relative to their own shot.
