## Context
GPU picking uses depth-tested opaque triangles and the projection of the last presented frame. Multi-selection uses string IDs. Input is pumped by wang-gui, and the Editor already owns mouse capture during camera and handle drags.
## Decisions
Use one clipped ID pass on release. Stream strips of at most 4 MiB; do not use projected bounding boxes or repeatedly read back on pointer moves. Keep the baseline selection for rollback and modifier operations. A 4 px drag threshold separates clicks. Unmodified Q remains pan; W/E/R allow marquee from empty space. The piercing menu uses per-object samples at one screen location, ordered by depth. Use the existing searchable virtual list.
## Risks
Capture loss, blur, minimization, stale projection, and GL errors must not commit a gesture. No persistent selection data, synthetic key injection into other apps, or changes to user projects.
## Ownership
Lead owns workspace integration, drawing and docs; geometry lane owns scene queries; gesture lane owns pure marquee state; input lane owns isolated native regression.
