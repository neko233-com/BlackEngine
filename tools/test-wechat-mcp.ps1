#requires -Version 7.5
# Smoke test the optional WeChat DevTools MCP stdio module.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$requests = @(
    @{ jsonrpc='2.0'; id=1; method='initialize'; params=@{} },
    @{ jsonrpc='2.0'; id=2; method='tools/list'; params=@{} },
    @{ jsonrpc='2.0'; id=3; method='tools/call'; params=@{ name='wechat_status'; arguments=@{} } }
) | ForEach-Object { $_ | ConvertTo-Json -Compress -Depth 6 }
$out = @($requests | & node (Join-Path $PSScriptRoot 'wechat-mcp/server.mjs') 2>&1) | Where-Object { $_ -match '^\{' }
if ($out.Count -ne 3) { throw "Expected 3 MCP responses, got $($out.Count): $($out -join ' ')" }
$init = $out[0] | ConvertFrom-Json
$list = $out[1] | ConvertFrom-Json
$status = $out[2] | ConvertFrom-Json
if (!$init.result.capabilities.tools -or $list.result.tools.Count -lt 7 -or $status.result.isError) {
    throw "MCP smoke failed: $($out -join ' ')"
}
[ordered]@{ ok=$true; tools=$list.result.tools.Count; status=($status.result.content[0].text | ConvertFrom-Json).ok } | ConvertTo-Json -Compress
