## Context

The editor and Player share import and skinning. A model may contain hostile texture paths and expensive compressed images. The user selects the model. The host owns the sibling inventory.

## Goals / Non-Goals

Inspect a complete bounded set, including Unicode filenames. Keep ordinary numbered maps and refuse incomplete replacements. Studio accepts an explicit VMD or derives a temporary pose from a compatible rig. IK solving, physics, expression playback and exact SDEF/QDEF remain outside this preview.

## Decisions

- Match a valid label only to an exact local directory entry. Any referenced numbered map selects the numbered inventory exclusively. Require completeness before publishing a group. Disallow links and traversal. Validate again before publishing GUIDs.
- Keep the default 16 Mi pixel upload contract. Allow explicit studio preparation up to 80 Mi pixels total, 4096² per map. Retain compressed byte caps of 16 MiB each and 32 MiB per set. Reject over-budget input.
- Limit inspector PMX/PMD meshes to 262,144 vertices and triangles each. Keep all static scene limits unchanged.
- Keep the Project Inspector on the bind pose without a matching VMD. In Studio only, prefer an explicit bone clip, then derive the idle from matching bind-space joints, then try a unique head turn. Otherwise retain rest. Never write a generated pose into the project.
- Record framebuffer dimensions separately from the desktop client. Use a real, fixed-size native GPU target for proof. Keep user-supplied models, texture bytes and test fixtures outside distributed libraries.

## Risks / Trade-offs

A fully decoded 80 Mi pixel set can occupy 320 MiB before GPU upload. Limit work to explicit inspection, release staging buffers and do not decode maps in the frame loop. The report counts detached CPU image bytes separately from upload scratch storage. Neither measurement establishes GPU memory reclamation.
