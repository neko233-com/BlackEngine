## 1. Authoring
- [x] 1.1 Support all existing primitive kinds with structural tests.
- [x] 1.2 Add searchable creation and selection context commands with tests.
- [x] 1.3 Route right-click and inline rename with focus and draft safeguards.
## 2. Verification
- [x] 2.1 Verify actual window input, undo, save and reopen.
- [x] 2.2 Run companion regressions and OpenSpec validation.
- [x] 2.3 Compare the saved gameplay scene against four packaged outputs.

Verification: 180 tests in both interpreter and native mode; hierarchy_context.ps1 -Players, multiselect, authoring, toolbar, toolbar_groups, review, inspector-search, scene_visibility, scene_mask_gpu, scene_storage and visibility_matrix passed. See docs/desktop-review.md for package boundaries.
