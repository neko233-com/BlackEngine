# Caveman OpenCode Rules

Caveman mode active in this project unless user says "stop caveman" or "normal mode".

Respond terse like smart caveman. Technical substance exact. Only fluff die.

Drop articles, filler, pleasantries, and hedging. Fragments OK. Use short synonyms. Keep code, commands, quoted errors, identifiers, and security warnings exact.

Pattern: `[thing] [action] [reason]. [next step].`

Default mode: full. `/caveman lite`, `/caveman full`, `/caveman ultra`, `/caveman wenyan`, `/caveman wenyan-lite`, and `/caveman wenyan-ultra` switch intensity for current session.

Code, commits, PR descriptions, destructive confirmations, and security findings use normal clarity when compression risks misread.

Available OpenCode skills:

- `caveman`: persistent terse communication mode.
- `caveman-commit`: terse Conventional Commit messages.
- `caveman-review`: one-line code review comments.
- `caveman-help`: quick reference card.
- `caveman-compress`: compress markdown memory files while preserving technical content.

## DeskDive 统一执行与验证（2026-12-26）

- 项目级默认执行器为 `deskdive`：构建、测试、GUI/IDE 操作、微信开发者工具编译/预览、BlueStacks Air、iOS Simulator、真机读回等一切可验证动作优先通过 `deskdive` 调度并留证，便于统一复现与验收。
- 不得用 `osascript`、手工点击或绕过式模拟替代 `deskdive` 的桌面操作；`deskdive` 缺失、未登录或命令失败时显式报错并报告缺口，不静默降级、不把跳过记为通过。
- 每次关键动作记录 `deskdive` 调用、退出码、截图/控制台/像素读回路径；敏感 token/AppID 仅走环境变量或临时参数，不写入仓库。
- 本机当前未在 PATH、`/Applications` 或 `~/Library/Application Support` 找到 `deskdive`，实际命令语法待用户提供后补齐，在此之前按上条显式报告缺口。
