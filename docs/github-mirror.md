# GitHub mirror auto-acceleration

`tools/github-mirror.ps1` translates canonical `https://github.com/OWNER/REPO(.git)` URLs (and canonical GitHub file URLs such as `/raw/...`) into multiple HTTPS mirror channels, measures access latency per channel, ranks fastest-first, and fails over across **all** channels.

## Channels

Built-in channels (minimum 4, never a single channel):

| Channel | Template |
|---|---|
| `direct` | `{url}` |
| `ghfast.top` | `https://ghfast.top/{url}` |
| `gh-proxy.com` | `https://gh-proxy.com/{url}` |
| `ghproxy.net` | `https://ghproxy.net/{url}` |

Extra channels come from `$env:BE_GITHUB_MIRRORS`: semicolon-separated templates containing `{url}` exactly once, HTTPS only, no credentials/query/fragment. Invalid templates fail explicitly. Example:

```powershell
$env:BE_GITHUB_MIRRORS = 'https://mirror.example.net/{url};https://ghproxy.cc/{url}'
```

## Auto selection

`-Action Probe` sends a short ranged GET to `https://github.com/neko233-com/vbuilder/raw/main/README.md` (override `-ProbeUrl`) through each channel, records elapsed milliseconds and HTTP success, and ranks successful channels fastest-first; failed/unmeasured channels stay at the end so every channel is still attempted. Probe results are cached in-process for the lifetime of the pwsh process (no persistent cache file). `-Offline` skips probing and uses the deterministic built-in channel order.

Actions:

```powershell
pwsh -NoProfile -File ./tools/github-mirror.ps1 -Action Translate -Url 'https://github.com/neko233-com/vbuilder.git'
pwsh -NoProfile -File ./tools/github-mirror.ps1 -Action Probe
pwsh -NoProfile -File ./tools/github-mirror.ps1 -Action Resolve -Url 'https://github.com/neko233-com/vbuilder.git'
pwsh -NoProfile -File ./tools/github-mirror.ps1 -Action GitClone -Url 'https://github.com/neko233-com/vbuilder.git' -OutFile ../vbuilder -Branch main
pwsh -NoProfile -File ./tools/github-mirror.ps1 -Action Download -Url 'https://github.com/neko233-com/vbuilder/raw/main/README.md' -OutFile ./README.md
```

`-Channels 'name|template[|probeMs],...'` injects deterministic channels and probe latencies (`fail` marks a failed probe) for offline tests. `-AllowLocalTestChannels` additionally permits local absolute-path channel templates when `-Channels` is injected; production channels are always HTTPS.

## Safety

- HTTPS only; canonical host must be `github.com` for `Probe`/`Resolve`/`GitClone`/`Download`. Non-GitHub URLs, credentials (`user:pass@`, token patterns), query strings, fragments and custom ports are rejected. `Translate` accepts canonical GitHub URLs including file paths.
- Never writes tokens or credentials; error text is sanitized.
- `GitClone` clones from the fastest working mirror then immediately runs `git remote set-url origin <canonical URL>`, so strict origin verification keeps passing.
- Clone/download try channels in speed order and fall back across **every** channel before failing with an explicit error listing all attempted channel names. No silent fallback outside the channel set.

## Local user-owned copies

Third-party authoring tools (Blender MCP, Tripo, Suno, vbuilder and optional SDK
siblings) may be pulled and edited by the user without following the upstream
git repository. Pass `-LocalCopy <dir>` (or set `BE_AI_LOCAL_COPY`) to
`tools/dcc-blender.ps1` or `tools/mcp-adapters.ps1`: all GitHub probing, mirror
download and upstream origin verification are skipped, the local directory is
authoritative, and the engine never overwrites user edits. Multi-channel mirror
acceleration applies only to explicit network fetch/clone actions.

## ensure-vbuilder integration

`tools/ensure-vbuilder.ps1` calls `github-mirror.ps1 -Action Resolve` only when cloning a canonical `https://github.com/...` repository and not in `-Offline`/`-Action Verify` mode. The resolved mirror URL is used solely for `git clone`; `$normalizedExpected` and `origin` remain canonical `$RepoUrl`. Local bare repository fixtures and non-GitHub URLs are untouched.

Verification:

```powershell
pwsh -NoProfile -File ./tools/test-github-mirror.ps1
pwsh -NoProfile -File ./tools/test-vbuilder-skill.ps1
```
