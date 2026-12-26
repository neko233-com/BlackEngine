# BlackEngine desktop project

Use PowerShell 7.7+ and the trusted engine installation. Keep source files in UTF-8. Set `$engine` to the installation root and run these from the project directory.

```powershell
$project = $PWD.Path
$templates = Join-Path $engine 'tools/templates.ps1'
$be = Join-Path $engine 'tools/be.ps1'
& $templates -Action List
& $templates -Action Info -Project $project
& $templates -Action Check -Project $project
& $be editor inspect $project agent
& $be editor inspect $project studio
& $be editor inspect $project game
& $be editor inspect $project scene --query Hero
```

- Read `blackengine.project.json` and `game.settings.json` first. Check validates `src/main.wang` and the gameplay entry if declared. A successful check does not run a player. Keep `player.settings.json` and its application ID stable. Do not edit generated files in `build/`.
- Use the editor agent for project edits. Inspect the target and use its fresh revision. For example, preview a speed change with `& $be editor preview $project game --expect $revision --speed 2`. Review the diff. To save, repeat the same arguments with `patch` and add `--expect-next $nextRevision` using the preview's nextRevision. On conflict read and preview again. Preserve unsaved work.
- Project Studio exposes pixel, Aseprite, Tiled, atlas, terrain, audio and VFX recipes. Use `& $be editor preview $project studio --recipe $json` before saving with `patch`, the same recipe, `--expect $plan.revision --expect-next $plan.nextRevision`. A new output uses `missing`. Use PNG for game icons and square SVG output at assets/icon.svg for branding.
- Scene edits use stable node IDs and local transforms. Inspect a node with `& $be editor inspect $project scene --node 8` using an ID from the query. For a single scene batch pass `--edits` with one JSON array of up to 64 distinct nodes and 16384 characters. Keep gameplay code, scene assets and generated previews separate. Full also offers `& $be agent tools` for in-memory editor operations in a separate session.
- In new gameplay projects, `FrameApiVersion()` returns 2. Call `frame` and read the current session's `poses` for 3D or `info` for 2D. Call `sprites` and read `batch` for 2D. The buffers stay with the session. Older projects keep their own contracts.
- Full can plan Git library dependencies with `& $be package plan $project tween`. The plan leaves manifests unchanged. Use `& $be modules plan $project` to inspect gameplay stripping and `& $be modules verify $output` to check a built module set.
- Default skills: the official `BlackEngine-agent-skills` module is enabled by default (built-in snapshot ships in the desktop package). Run `& $be skill import $project` to write `.agents/skills` + `.opencode/skills` (add `--agents all` for Claude Code/Cursor/Copilot/Codex dirs); `& $be skill materialize $project` is the legacy alias; update with `& $be skill update $project` (offline: `--offline`), verify with `& $be skill verify $project`. Includes `vbuilder` (auto-pull sibling `../vbuilder` on online import; `& $be vbuilder ensure`), `blackengine-art-spec` (art naming/size outline) and `blackengine-audio-spec` (mp3 bgm/voice/sfx config tables, demo placeholders only, no synthesized audio).
- Use high-resolution artwork and antialiased text. Respect explicit resolution and orientation settings. New projects default to 1920×1080.

## Desktop limits

The sample README may describe the source distribution. Desktop projects omit its test fixtures. Use a matching source checkout and its fixtures for Test. Replay needs the replay checker and Node.js and covers only the software demo. The bundled Build, Play and Verify template scripts target Windows x64 Full. The older WValue exporter cannot consume frame API 2. Test gameplay through the current Wang Player or build a module inventory with Full. Software player builds also need matching Wang AOT runtime sources. Do not install tools, regenerate the project or overwrite assets to work around missing capabilities.
