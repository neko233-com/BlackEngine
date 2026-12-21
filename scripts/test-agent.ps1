#requires -Version 7.5
# Engine CLI acceptance: drive src/AgentCli.wang through tools/be.ps1 agent.
param(
    [string]$OutFile = 'build/ci/agent-cli.json'
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'scripts/guard.ps1')
$env:WANG_EXE = Get-Wang
$be = Join-Path $root 'tools/be.ps1'
$reportPath = if ([IO.Path]::IsPathRooted($OutFile)) { $OutFile } else { Join-Path $root $OutFile }
$reportDir = Split-Path -Parent $reportPath
if ($reportDir -and !(Test-Path -LiteralPath $reportDir)) { New-Item -ItemType Directory -Path $reportDir -Force | Out-Null }

$script:passed = 0
$script:failed = 0
$script:checks = [System.Collections.Generic.List[object]]::new()
function Check([string]$Name, [bool]$Condition, [string]$Detail = '') {
    if ($Condition) {
        $script:passed++
        Write-Host "PASS $Name"
    } else {
        $script:failed++
        Write-Host "FAIL $Name $Detail"
    }
    $script:checks.Add([ordered]@{ name = $Name; ok = $Condition; detail = $Detail })
}
function Invoke-Agent([string[]]$AgentArgs) {
    $text = (& $be agent @AgentArgs 2>&1 | Out-String).Trim()
    $code = $LASTEXITCODE
    if ($null -eq $code) { $code = 0 }
    if ($code -ne 0) { throw "be agent $($AgentArgs -join ' ') failed ($code): $text" }
    return $text
}
function Convert-Json([string]$Text) {
    return ($Text | ConvertFrom-Json -AsHashtable)
}

Push-Location $root
try {
    $tools = Convert-Json (Invoke-Agent @('tools'))
    $toolList = @($tools.tools)
    Check 'tools lists 18 tools' ($toolList.Count -eq 18) "count=$($toolList.Count)"
    Check 'tools has no JSON-RPC envelope' (-not $tools.ContainsKey('jsonrpc'))
    Check 'tools keeps registration order' ($toolList[0].name -eq 'editor.scene.list' -and $toolList[1].name -eq 'editor.stats') "$($toolList[0].name),$($toolList[1].name)"

    $resources = Convert-Json (Invoke-Agent @('resources'))
    $resList = @($resources.resources)
    Check 'resources lists 2 resources' ($resList.Count -eq 2) "count=$($resList.Count)"
    Check 'resources exposes scene uri' ($resList[0].uri -eq 'blackengine://scene') "$($resList[0].uri)"

    $scene = Convert-Json (Invoke-Agent @('resource', 'blackengine://scene'))
    Check 'resource reads live scene' ($scene.ok -eq $true -and $scene.mimeType -eq 'application/yaml' -and $scene.text.StartsWith('version: 1'))

    $stats = Invoke-Agent @('stats')
    Check 'stats reports tool count' ($stats -match '^tools=18 ')

    $call = Convert-Json (Invoke-Agent @('call', 'editor.stats'))
    Check 'call dispatches editor.stats' ($call.ok -eq $true -and $call.entities -eq 4) "entities=$($call.entities)"

    $bad = Convert-Json (Invoke-Agent @('call', 'editor.nope'))
    Check 'call rejects unknown tool' ($bad.ok -eq $false -and $bad.error -match 'unknown tool')

    $batchArg = '[{"tool":"editor.entity.add","args":{}},{"tool":"editor.stats","args":{}},{"tool":"editor.undo","args":{}}]'
    $batch = @(Convert-Json (Invoke-Agent @('batch', $batchArg)))
    Check 'batch returns one result per tool' ($batch.Count -eq 3) "count=$($batch.Count)"
    Check 'batch keeps EditorState across calls' ($batch[0].ok -eq $true -and $batch[1].entities -eq 5 -and $batch[2].undone -eq $true) "$($batch[1].entities)/$($batch[2].undone)"

    $hand = @(Convert-Json (Invoke-Agent @('batch', (Get-Content -LiteralPath 'examples/agent/Hand.json' -Raw))))
    Check 'Prefab maps local IDs in order' ($hand[0].ok -and $hand[0].mapping[1].localId -eq 20 -and $hand[0].mapping[1].id -eq 5)
    Check 'Prefab undo and redo change the whole group' ($hand[1].entities -eq 4 -and $hand[2].entities -eq 6 -and $hand[3].entity.name -eq 'RightCard')

    $pack = Convert-Json (Invoke-Agent @('pack'))
    Check 'pack emits schema 1 snapshot' ($pack.schema -eq 1 -and @($pack.tools).Count -eq 18 -and -not $pack.ContainsKey('protocolVersion')) "schema=$($pack.schema)"

    $packText = Invoke-Agent @('pack', 'text')
    Check 'pack text is deterministic plain text' ($packText.StartsWith('BlackEngine context pack') -and $packText.Contains('schema: 1'))
} finally {
    Pop-Location
}

$result = [ordered]@{
    schema = 1
    kind = 'agent-cli'
    ok = ($script:failed -eq 0)
    passed = $script:passed
    failed = $script:failed
    wang = $env:WANG_EXE
    checks = @($script:checks)
}
Set-Content -LiteralPath $reportPath -Value ($result | ConvertTo-Json -Depth 6) -Encoding utf8NoBOM
Write-Host "result: $($script:passed) passed, $($script:failed) failed -> $reportPath"
if ($script:failed -gt 0) { exit 1 }
exit 0
