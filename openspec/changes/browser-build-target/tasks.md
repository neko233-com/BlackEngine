## Implementation
- [x] 1.1 Add Web and update post scope
- [x] 1.2 Exercise native build dispatch, exclusions, output and regressions
- [x] 1.3 Rebuild and verify installed Editor (build/studio-release-dca9a7b82d22433da31b5d6e59b807ae/installed.log)

## Local evidence
- Native 1920×1080 Web builds with Cinema: build/web-ui-435cce92bb17470eb990f44620fc39d5; Mini Game exports: build/damage-ui-c5fcd6e1d0214f3d9e8fd6b071455f83. Verified path retention and copy-button availability without writing the user's clipboard.
- 426 tests each in interpreter and native AOT.
