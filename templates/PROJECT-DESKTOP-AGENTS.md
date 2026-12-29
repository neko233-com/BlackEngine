# BlackEngine desktop project

Open the directory or its `project.toml` descriptor from the project hub. Use `be vcs providers` to inspect available version control providers and `be vcs status PROJECT` to inspect changes. Keep project history, identity and user files intact.

Use the current Wang syntax in project code and generated files. Use `const` for immutable bindings and `var` for mutable bindings. Use PascalCase in every annotation segment, including `@Version`, `@Test` and `@Editor.Button`. Keep the GUI package on the stable release and commit reviewed with the engine.

Use the native Wang CLI at the trusted installation root (`be.exe` on Windows). Run `be download list`, `be check PROJECT` or `be build PROJECT [NEW_DIRECTORY]` with the project path. The CLI reports JSON and a nonzero exit code on failure. Use `be download install wang` to prepare the compiler. Install multiple optional components in parallel with `be download install node xcodegen` on macOS. Do not accept SDK terms or remove components on behalf of another user without their permission.

Use `be player web|apk|aab|ios PROJECT [NEW_DIRECTORY]` for native exports. The CLI uses the compiler and SDKs from Download Center. Web requires `web`, Android requires `android` and `android-sdk`, iOS requires `ios`, `xcodegen` and Apple development tools. Use `be download status ID` to diagnose missing components. Android builds are development signed. Xcode manages iOS signing. Particle and post-processing settings come from `assets/particles.json` and `assets/post.json`. Live2D evaluation requires `live2d`, and browser rendering additionally requires `live2d-web`.

Keep source files in UTF-8. Run the installed CLI from its trusted directory. Substitute the actual project path for PROJECT.

```sh
./be status
./be check PROJECT
./be editor inspect PROJECT agent
./be editor inspect PROJECT studio
./be editor inspect PROJECT game
./be editor inspect PROJECT scene --query Hero
```

- Read `blackengine.project.json` and `game.settings.json` first. Check validates `src/main.wang` and the gameplay entry if declared. A successful check does not run a player. Keep `player.settings.json` and its application ID stable. Do not edit generated files in `build/`.
- Use the editor agent for project edits. Inspect the target and use its fresh revision. For example, preview a speed change with `./be editor preview PROJECT game --expect $revision --speed 2`. Review the diff. To save, repeat the same arguments with `patch` and add `--expect-next $nextRevision` using the preview's nextRevision. On conflict read and preview again. Preserve unsaved work.
- Project Studio exposes pixel, Aseprite, Tiled, atlas, terrain, audio and VFX recipes. Use `./be editor preview PROJECT studio --recipe $json` before saving with `patch`, the same recipe, `--expect $plan.revision --expect-next $plan.nextRevision`. A new output uses `missing`. Use PNG for game icons and square SVG output at assets/icon.svg for branding.
- Scene edits use stable node IDs and local transforms. Inspect a node with `./be editor inspect PROJECT scene --node 8` using an ID from the query. For a single scene batch pass `--edits` with one JSON array of up to 64 distinct nodes and 16384 characters. Keep gameplay code, scene assets and generated previews separate. Full also offers `./be agent tools` for in-memory editor operations in a separate session.
- In new gameplay projects, `FrameApiVersion()` returns 2. Call `frame` and read the current session's `poses` for 3D or `info` for 2D. Call `sprites` and read `batch` for 2D. The buffers stay with the session. Older projects keep their own contracts.
- Full can plan Git library dependencies with `./be package plan PROJECT tween`. The plan leaves manifests unchanged. Use `./be modules plan PROJECT` to inspect gameplay stripping and `./be modules verify $output` to check a built module set.
- Default skills: the official `BlackEngine-agent-skills` module is enabled by default (built-in snapshot ships in the desktop package). Run `./be skill import PROJECT` to write `.agents/skills` + `.opencode/skills` (add `--agents all` for Claude Code/Cursor/Copilot/Codex dirs); `./be skill materialize PROJECT` is the legacy alias; update with `./be skill update PROJECT` (offline: `--offline`), verify with `./be skill verify PROJECT`.
- Use high-resolution artwork and antialiased text. Respect explicit resolution and orientation settings. New projects default to 1920×1080.

## Optional demos

Run `./be template list` to inspect available sources. Create a fresh project with `./be template init demo3d <new-directory>` or supply an HTTPS Git or ZIP URL using `--git` or `--http`. Fetch a requested sample explicitly with `./be demo fetch demo2d http` or `./be demo fetch demo3d git`. Use `./be init template 3d <new-directory>` for a separate project. Choose New Project in the project hub to create a blank 2D or 3D project offline.

## Trust and maintenance

Use `./be help` for installed commands. Opening a project does not run its code. Only execute project code, providers or extensions from a trusted checkout with explicit authorization. Keep downloads separate from the installation. Run `./be maintain --dry-run` to inspect expired cache entries before cleanup. Source-repository test and release scripts are not included in the desktop package.
