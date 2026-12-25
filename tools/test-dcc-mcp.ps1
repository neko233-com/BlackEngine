#requires -Version 7.7
# Headless gate for the AI-group DCC/MCP authoring adapters.
# Pure offline: no Blender, no MCP endpoint, no GitHub download, no visual step.
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

. (Join-Path $PSScriptRoot '../scripts/guard.ps1')
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$wang = Get-Wang
$checks = 0
$assert = {
    param([bool]$Condition, [string]$Label)
    if (!$Condition) { throw "FAIL: $Label" }
    $script:checks++
}

# Offline gate must not inherit an endpoint from the shell.
$envKeys = @('BE_BLENDER_MCP_URL','BE_BLENDER_MCP_CMD','BE_BLENDER_MCP_ARGS','BE_BLENDER_EXE','BE_BLENDER_PATH','BE_BLENDER_MCP_CONFIG','BE_MCP_TRIPO_URL','BE_MCP_SUNO_URL')
$saved = @{}
foreach ($key in $envKeys) { $saved[$key] = [Environment]::GetEnvironmentVariable($key); [Environment]::SetEnvironmentVariable($key, $null) }

$packages = @(
    @{ Name = 'BlackEngine-DCC-Blender'; Test = 'Adapter.test.wang' }
    @{ Name = 'BlackEngine-MCP-Tripo'; Test = 'Adapter.test.wang' }
    @{ Name = 'BlackEngine-MCP-Suno'; Test = 'Adapter.test.wang' }
)

try {
    foreach ($pkg in $packages) {
        $dir = Join-Path (Join-Path $root 'packages') $pkg.Name
        $entry = Join-Path $dir 'src/Adapter.wang'
        $test = Join-Path $dir "tests/$($pkg.Test)"
        $graph = Invoke-BeProcess $wang @('package-graph', $entry, '--json') 60
        & $assert ("$graph" -match '"ok":true') "$($pkg.Name) package-graph"
        $ownership = Invoke-BeProcess $wang @('check', $test, '--ownership') 60
        & $assert ("$ownership" -match 'ownership: ok') "$($pkg.Name) check --ownership"
        $vm = Invoke-BeProcess $wang @('test', $test, '--strict', '-j', '1') 180
        & $assert ("$vm" -match 'result: [1-9][0-9]* passed, 0 skipped, 0 failed') "$($pkg.Name) VM tests"
        $native = Invoke-BeProcess $wang @('test', $test, '--strict', '--native', '-j', '1') 240
        & $assert ("$native" -match 'native: [1-9][0-9]* passed, 0 failed, 0 unsupported') "$($pkg.Name) native tests"
    }

    $blenderCli = Join-Path $PSScriptRoot 'dcc-blender.ps1'
    $detect = & $blenderCli -Action detect | ConvertFrom-Json
    & $assert ($detect.ok -and !$detect.didInstall -and !$detect.blender.found) 'dcc-blender detect (offline, no install)'
    $check = & $blenderCli -Action check | ConvertFrom-Json
    & $assert ($check.ok -and $check.checks -ge 6) 'dcc-blender check'
    $status = & $blenderCli -Action status | ConvertFrom-Json
    & $assert (!$status.ok -and $status.status -eq 'blocked' -and $status.reason.Contains('[blocked] endpoint not configured')) 'dcc-blender status blocked'
    $exportBlocked = & $blenderCli -Action export -Project $root -Target 'assets/../escape.glb' | ConvertFrom-Json
    & $assert (!$exportBlocked.ok -and $exportBlocked.reason.Contains('traversal')) 'dcc-blender export traversal refusal'
    $offlineInstall = & $blenderCli -Action install -InstallDir (Join-Path $root '.be-dcc-mcp-probe-none') -Offline | ConvertFrom-Json
    & $assert (!$offlineInstall.ok -and $offlineInstall.reason.Contains('[blocked]')) 'dcc-blender install -Offline explicit block'

    $adaptersCli = Join-Path $PSScriptRoot 'mcp-adapters.ps1'
    $probe = Join-Path ([IO.Path]::GetTempPath()) ('be-dcc-mcp-' + [Guid]::NewGuid().ToString('N'))
    [void][IO.Directory]::CreateDirectory($probe)
    try {
        $local = & $blenderCli -Action install -LocalCopy $probe -InstallDir $probe | ConvertFrom-Json
        & $assert ($local.ok -and $local.status -eq 'local-copy-owned' -and !$local.upstreamTracked -and $local.userEditable) 'dcc-blender local-copy override skips upstream install'
        $localDetect = & $blenderCli -Action detect -LocalCopy $probe | ConvertFrom-Json
        & $assert ($localDetect.localCopy.present -and !$localDetect.localCopy.upstreamTracked) 'dcc-blender detect local copy'
        $localSuno = & $adaptersCli -Adapter suno -Action capabilities -LocalCopy $probe | ConvertFrom-Json
        & $assert ($localSuno.localCopy.path -eq [IO.Path]::GetFullPath($probe) -and !$localSuno.localCopy.upstreamTracked) 'mcp-adapters local copy capability'
        $localTripo = & $adaptersCli -Adapter tripo -Action install -LocalCopy $probe | ConvertFrom-Json
        & $assert ($localTripo.ok -and $localTripo.status -eq 'local-copy-owned' -and !$localTripo.upstreamTracked) 'mcp-adapters local-copy override skips upstream install'
        $fixtures = @{
            tripo = [ordered]@{
                req = '{"jsonrpc":"2.0","id":"be-tripo-1","method":"generate_model","params":{}}'
                ok = '{"jsonrpc":"2.0","id":"be-tripo-1","result":{"staged":".be-authoring/tripo/hero.glb"}}'
                bad = '{"jsonrpc":"2.0","id":"be-tripo-1","result":{"staged":"assets/models/hero.glb"}}'
            }
            suno = [ordered]@{
                req = '{"jsonrpc":"2.0","id":"be-suno-1","method":"generate_audio","params":{}}'
                ok = '{"jsonrpc":"2.0","id":"be-suno-1","result":{"workspace":".be-authoring/suno/theme.wav"}}'
                bad = '{"jsonrpc":"2.0","id":"be-suno-1","result":{"workspace":"assets/audio/theme.wav"}}'
            }
        }
        foreach ($name in @('tripo','suno')) {
            $cap = & $adaptersCli -Adapter $name -Action capabilities | ConvertFrom-Json
            & $assert ($cap.ok -and !$cap.autoAddToRuntime -and $cap.endpointStatus.Contains('[blocked] endpoint not configured')) "mcp-adapters $name capabilities"
            $stat = & $adaptersCli -Adapter $name -Action status | ConvertFrom-Json
            & $assert (!$stat.ok -and $stat.status -eq 'blocked' -and $stat.reason.Contains('[blocked] endpoint not configured')) "mcp-adapters $name status blocked"
            $reqFile = Join-Path $probe "$name-req.json"
            $okFile = Join-Path $probe "$name-ok.json"
            $badFile = Join-Path $probe "$name-bad.json"
            $malformedFile = Join-Path $probe "$name-malformed.json"
            [IO.File]::WriteAllText($reqFile, $fixtures[$name].req)
            [IO.File]::WriteAllText($okFile, $fixtures[$name].ok)
            [IO.File]::WriteAllText($badFile, $fixtures[$name].bad)
            [IO.File]::WriteAllText($malformedFile, '{"jsonrpc":"1.0","id":"x"}')
            $valid = & $adaptersCli -Adapter $name -Action validate -RequestFile $reqFile -ResponseFile $okFile | ConvertFrom-Json
            & $assert ($valid.ok -and !$valid.runtimeAdded) "mcp-adapters $name validate staged"
            $rejectRuntime = & $adaptersCli -Adapter $name -Action validate -RequestFile $reqFile -ResponseFile $badFile | ConvertFrom-Json
            & $assert (!$rejectRuntime.ok -and $rejectRuntime.status -eq 'blocked') "mcp-adapters $name validate rejects runtime path"
            $rejectMalformed = & $adaptersCli -Adapter $name -Action validate -RequestFile $reqFile -ResponseFile $malformedFile | ConvertFrom-Json
            & $assert (!$rejectMalformed.ok) "mcp-adapters $name validate rejects bad envelope"
            $installGuard = & $adaptersCli -Adapter $name -Action install | ConvertFrom-Json
            & $assert (!$installGuard.ok -and $installGuard.reason.Contains('-AllowInstall')) "mcp-adapters $name install guard"
        }
    } finally {
        foreach ($item in (Get-ChildItem -LiteralPath $probe -Force -ErrorAction SilentlyContinue)) { [IO.File]::Delete($item.FullName) }
        [IO.Directory]::Delete($probe, $false)
    }
    [Console]::Out.WriteLine((ConvertTo-Json -Compress -Depth 4 -InputObject @{
        ok = $true; gate = 'dcc-mcp-headless'; checks = $checks
        wang = $wang; packages = $packages.Count; endpoints = 'blocked-explicit'
        hardwareVerified = $false; modelSuccess = $false
    }))
} finally {
    foreach ($key in $envKeys) { [Environment]::SetEnvironmentVariable($key, $saved[$key]) }
}
