# BlackEngine-MCP-Suno

AI 组 Suno MCP 客户端适配包。纯 Wang 确定性契约：JSON-RPC 2.0 信封校验、能力清单、编辑器专用音频工作区命名规则；不联网、不存凭据、不自动改工程包。

- 端点仅由宿主环境变量 `BE_MCP_SUNO_URL` 配置，限本地 HTTP；未配置必须显式 `[blocked] endpoint not configured`。
- `WorkspacePath(name)` 只生成 `.be-authoring/suno/<name>.wav`；`IsEditorOnly` 拒绝路径穿越、点段与隐藏目录。
- `RuntimeAssetAllowed(path)` 恒为 `false`，`Capabilities()` 声明 `editorOnly:true`、`runtimeTarget:""`、`autoAddToRuntime:false`；Suno 音频永不自动进入运行时资源包。
- `ValidateStaging(response,name)` 要求合法 JSON-RPC 成功响应且输出落在编辑器工作区，拒绝任何 `assets/` 路径。

宿主 CLI：`tools/mcp-adapters.ps1 -Adapter suno -Action capabilities|status|request|validate`。总览见 [docs/dcc-mcp-adapters.md](../../docs/dcc-mcp-adapters.md)。

## 定向复验

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
$test = 'packages/BlackEngine-MCP-Suno/tests/Adapter.test.wang'
Invoke-BeProcess $w @('check', $test, '--ownership') 60
Invoke-BeProcess $w @('test', $test, '--strict', '-j', '1') 120
Invoke-BeProcess $w @('test', $test, '--strict', '--native', '-j', '1') 180
```
