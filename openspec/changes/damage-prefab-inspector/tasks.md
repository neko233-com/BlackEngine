## 1. Inspector
- [x] 1.1 Add projection-independent Inspector controls for project scripts, ownership and sprites
- [x] 1.2 Route pointer capture, cancel, save, undo, redo and dirty-state guards
- [x] 1.3 Document creation and use

## 2. Verification
- [x] 2.1 Verify Editor unit suites, disposable native window and reopen
- [x] 2.2 Verify generated player and project component tests
- [x] 2.3 Verify package, install and maximized launch

## Windows x64 evidence
- Native pointer capture, cancel, digit/owner/script drops, invalid input, save/reload and external source preservation: damage-ui-dfce85b9922942a5b01b8f7c350d8157. This earlier functional test was below Full HD. It is not a layout acceptance capture. Foreground drag rerun on the larger window was blocked by focus.
- Full HD window, Damage Inspector and two target pages, unsaved-prefab guard and both actual exports: damage-ui-abfbbb323c584c659a255eec2ef2eb12. Single-Game 3840 × 2054 composition: solo-773ba4e343564fdb9245afc117aa3607 (-Damage) and solo-42cd26cc652e437892308dd5168084b4 (-Split).
- See desktop-mini-game-targets for the integrated package.
