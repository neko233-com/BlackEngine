# BlackEngine-MCP-Tripo

AI 组 Tripo MCP 客户端适配包。纯 Wang 确定性契约：JSON-RPC 2.0 信封校验、能力清单、暂存与运行时资产命名边界；不联网、不存凭据、不自动改工程包。

- 端点仅由宿主环境变量 `BE_MCP_TRIPO_URL` 配置，限本地 HTTP；未配置必须显式 `[blocked] endpoint not configured`。
- 生成输出先落到编辑器专用暂存区 `.be-authoring/tripo/<name>.glb`，`ValidateStaging` 拒绝响应直接指向 `assets/models/`。
- `ModelPath(name)` 给出显式提升后的运行时目标 `assets/models/<name>.glb`；`PromotionCandidate` 只在调用方显式提升时映射，客户端永不自动加入运行时包。
- `RuntimeAssetAllowed(path)` 接受 `assets/models/<safe>.glb`，拒绝暂存区、路径穿越和隐藏目录。

宿主 CLI：`tools/mcp-adapters.ps1 -Adapter tripo -Action capabilities|status|request|validate`。总览见 [docs/dcc-mcp-adapters.md](../../docs/dcc-mcp-adapters.md)。

## 定向复验

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
$test = 'packages/BlackEngine-MCP-Tripo/tests/Adapter.test.wang'
Invoke-BeProcess $w @('check', $test, '--ownership') 60
Invoke-BeProcess $w @('test', $test, '--strict', '-j', '1') 120
Invoke-BeProcess $w @('test', $test, '--strict', '--native', '-j', '1') 180
```
