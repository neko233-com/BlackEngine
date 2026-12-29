# BlackEngine Editor Rules

- Use the current Wang language for editor code and generated files. Use `const` for immutable bindings, `var` for mutable bindings and PascalCase for each annotation segment. Take wang-gui from its newest compatible stable release tag with the exact revision in the lock. Check updates with `be update-gui` and verify with `be gui check`.

- Editor implementation lives in editor/ and the engine's src/editor/. Keep wang-gui as its independent locked package via editor/wang.toml and editor/wang.lock; resolve it with `GetBeGuiRoot` in `tools/source/Build.wang` and do not maintain a copy.
- Use the global Wang selected by the repository resolver for source development. Verify the locked release for distribution. Editor and engine share docs/interface-lock.md; update it in the same change when public signatures change.
- Opening a project is read-only and does not run project code. Writes, hot reload, play, and installs require an explicitly trusted project or disposable QA copy. Preserve applicationId, user scenes, and release identity.
- Run relevant Wang headless tests first, then editor input/layout tests as needed. Start real windows or GPU readback only for behavior that changes visible output.
- Start development through `be editor check` with the global Wang toolchain. Do not install, package, overwrite, or replace a resident Editor unless the user requests it.
- Use docs/desktop-review.md, docs/unified-editor.md, and focused test scripts for interaction details.
