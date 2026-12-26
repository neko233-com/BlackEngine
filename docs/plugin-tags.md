# Plugin tag CSV index

`tools/plugin-tags.csv` is the master searchable index for all packages, engine module directories, tool scripts and AI authoring tools. Every plugin carries its own tags; no entry is left untyped or tagged `misc`.

## Master CSV schema

Header: `id,name,scope,group,tags,editor_only,path,status,notes`

- `id`: unique identifier (`packages/<name>`, `src/<name>`, `tools/<dir>`, `tools/<file>.ps1`, or authoring-tool id like `BlackEngine-VfxStudio`).
- `name`: display/folder name.
- `scope`: `package` | `module` | `tool-dir` | `tool` | `authoring`.
- `group`: explicit group tag. New authoring tools use `AI`; historical entries use `core`, `render`, `physics`, `network`, `ui`, `asset`, `audio`, `tool`, `editor`, `platform`, `integration`, `gameplay`, `vfx`, `dcc`, `mcp`.
- `tags`: semicolon-separated lowercase keywords, CSV-safe quoting when fields contain commas.
- `editor_only`: `true` | `false`; `true` entries are never packaged for runtime.
- `path`: repository-relative entry path.
- `status`: `active` | `builtin` | `adapter` | `external` | `planned`.
- `notes`: `key=value;...` extras (requires, packaging, github, entry, prefab naming).

## Per-plugin self-tags

Every directory under `packages/*/`, `src/*/` and `tools/*/` owns a `tags.csv` with header:

```
id,group,tags,editor_only,status
```

Self-tags are authored by the plugin directory. `tools/plugin-tags.ps1 -Action sync` aggregates all self-tag files, derives rows for `tools/*.ps1` scripts, adds the seven `AI` authoring entries, sorts by `id`, and writes the master CSV deterministically. `check` fails on missing/stale/mismatched self-tags, duplicate ids, invalid headers, tampered `AI` group entries, and any runtime file (`src/main.wang`, `src/runtime/*`, `src/core/*`, `templates/sources/*`) referencing an `editor_only=true` path.

## AI group entries

| id | status | editor_only | entry |
|---|---|---|---|
| `BlackEngine-VfxStudio` | builtin | true | `src/editor/VfxStudio.wang` (`tools/vfx-studio.ps1`); editor-only textures; prefabs `vfx_world_{module}_{unique}.prefab`, `vfx_ui_{module}_{unique}.prefab` |
| `BlackEngine-PixelStudio` | builtin | true | `src/editor/PixelStudio.wang` (`tools/pixel-studio.ps1`) |
| `BlackEngine-AudioStudio` | builtin | true | `src/editor/AudioStudio.wang` (`tools/audio-studio.ps1`) |
| `BlackEngine-DCC-Blender` | adapter | true | `tools/dcc-blender.ps1` (Blender MCP, optional quick install) |
| `BlackEngine-MCP-Tripo` | adapter | true | `tools/mcp-adapters.ps1` (3D generation MCP) |
| `BlackEngine-MCP-Suno` | adapter | true | `tools/mcp-adapters.ps1` (music/audio MCP) |
| `vbuilder` | external | false | `skills/agent-skills/skills/vbuilder/SKILL.md`, `https://github.com/neko233-com/vbuilder.git`（BlackEngine-agent-skills 默认技能） |

## Commands

```powershell
pwsh -NoProfile -File ./tools/plugin-tags.ps1 -Action list
pwsh -NoProfile -File ./tools/plugin-tags.ps1 -Action search -Query spine
pwsh -NoProfile -File ./tools/plugin-tags.ps1 -Action group -Group AI
pwsh -NoProfile -File ./tools/plugin-tags.ps1 -Action check
pwsh -NoProfile -File ./tools/plugin-tags.ps1 -Action sync
pwsh -NoProfile -File ./tools/plugin-tags.ps1 -Action sync -GenerateMissing
pwsh -NoProfile -File ./tools/plugin-tags.ps1 -Action add -PluginDir packages/vfx -Group vfx -Tags 'vfx;particle'
pwsh -NoProfile -File ./tools/test-plugin-tags.ps1
```

`-Root` and `-Master` override the repository root and master CSV path for isolated verification fixtures.
