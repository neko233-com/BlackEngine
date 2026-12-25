# BlackEngine-DCC-Blender

AI 组外围创作工具适配包。只定义 Blender MCP 桥的确定性纯 Wang 契约：JSON-RPC 2.0 信封校验、能力清单和 GLB 导入边界；不启动进程、不联网、不访问文件、不声明硬件或建模成功。

- 大型 3D 建模明确委派给 `vbuilder` 或用户自己的 Blender MCP；引擎不内置 Blender，不内置模型素材。
- `Envelope(text)` 校验 `jsonrpc:"2.0"`、`id`、请求/响应互斥、`result`/`error` 互斥、错误对象 `code`+`message`、重复键、未知成员、深度与体积预算。
- `Capabilities()` 返回 `blackengine.dcc-blender/1` 能力清单（本地 stdio/HTTP，`initialize|status|export`）。
- `ImportBoundary(relative)` / `ImportPath(root,relative)` 只接受规范化 `assets/**/*.glb|gltf`，拒绝 `..`、反斜杠、冒号、控制字符、`.be-` 目录与绝对路径。
- `StagedModelName(name)` 生成确定性暂存名称；`ValidateExport` 校验响应路径落在目标工程 `assets/` 内。

宿主 CLI：`tools/dcc-blender.ps1 -Action detect|install|start|status|export|check`。总览见 [docs/dcc-mcp-adapters.md](../../docs/dcc-mcp-adapters.md)。

## 定向复验

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
$test = 'packages/BlackEngine-DCC-Blender/tests/Adapter.test.wang'
Invoke-BeProcess $w @('check', $test, '--ownership') 60
Invoke-BeProcess $w @('test', $test, '--strict', '-j', '1') 120
Invoke-BeProcess $w @('test', $test, '--strict', '--native', '-j', '1') 180
```
