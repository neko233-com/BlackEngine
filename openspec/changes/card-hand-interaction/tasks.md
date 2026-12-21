## 1. Template

- [x] 1.1 Implement picking, hover, pointer capture, cancel and atomic lane play.
- [x] 1.2 Render the same hand state and document the input contract in the template's Hand.md.
- [x] 1.3 Verify rules in VM/native and inspect AOT preview pixels. Five rule tests per mode. Classic fan and cancelled drag both hashed to -933274224980221 on macOS.
- [x] 1.4 Test atlas quadrants, edges and badges in VM/native with an encoded fixture.
- [x] 1.5 Inspect three illustrated 720×1280 AOT frames against the procedural baseline. Nonblack counts were 921143, 921043 and 921083. All three matched PNG hashes from an isolated HEAD checkout of the original renderer and scene plus this change.
