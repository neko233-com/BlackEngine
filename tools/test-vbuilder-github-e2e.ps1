#requires -Version 7.7
# Real GitHub end-to-end verification for the bundled vbuilder default skill:
# fresh clone via default-skills Materialize (online) -> native Wang build -> `vbuilder spec` smoke
# -> vbuilder-pipe eval / trace determinism / verify / structured check failure -> GLB convert + inspect
# -> repeat ensure cache hit. Never touches the developer's live ../vbuilder checkout.
[CmdletBinding()]
param(
    [string]$RepoUrl = 'https://github.com/neko233-com/vbuilder.git',
    [string]$Branch = 'main',
    [string]$RepoDir = '',
    [switch]$KeepCheckout
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$engine = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$evidencePath = Join-Path $engine 'build/vbuilder-github-e2e-result.json'
[void][IO.Directory]::CreateDirectory((Split-Path -Parent $evidencePath))
$tmpRoot = Join-Path (Split-Path -Parent $engine) ('.vb-e2e-' + [Guid]::NewGuid().ToString('N').Substring(0, 12))
$createdTmpRoot = $false
$projectDir = Join-Path $tmpRoot 'project'
$explicitRepoDir = [bool]$RepoDir
if (-not $RepoDir) {
    $RepoDir = Join-Path (Split-Path -Parent $engine) ('vbuilder-e2e-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
}

$result = [ordered]@{ schema = 'blackengine.vbuilder-github-e2e/1'; ok = $false; steps = @(); repoDir = $RepoDir; error = '' }
function Add-Step([string]$Name, [bool]$Ok, [object]$Detail) {
    $result.steps = @($result.steps + [ordered]@{ name = $Name; ok = $Ok; detail = $Detail })
    if (-not $Ok) { throw "Step failed: $Name -> $($Detail | ConvertTo-Json -Compress -Depth 6)" }
}
function Invoke-Bin([string]$Exe, [string[]]$Arguments, [string]$WorkDir, [int]$Timeout = 120) {
    Push-Location -LiteralPath $WorkDir
    try {
        $out = @(& $Exe @Arguments 2>&1 | ForEach-Object { [string]$_ })
        return [ordered]@{ exit = $LASTEXITCODE; text = ($out -join "`n") }
    } finally { Pop-Location }
}
function Save-Result { ($result | ConvertTo-Json -Depth 12) | Set-Content -LiteralPath $evidencePath -Encoding utf8 }

try {
    [void][IO.Directory]::CreateDirectory($tmpRoot)
    $createdTmpRoot = $true
    [void][IO.Directory]::CreateDirectory($projectDir)

    # 1. Online Materialize into temp project pulling into an explicit isolated RepoDir.
    $matJson = @(& "$engine/tools/default-skills.ps1" -Action Materialize -Project $projectDir -RepoDir $RepoDir -RepoUrl $RepoUrl -Branch $Branch)
    $mat = $matJson[-1] | ConvertFrom-Json -DateKind String
    Add-Step 'materialize-online-clone' ($mat.ok -and $mat.ensure.ok -and $mat.ensure.smoke -and -not $mat.ensure.dirty) @{
        action = $mat.ensure.action; commit = $mat.ensure.commit; dirty = $mat.ensure.dirty; binary = $mat.ensure.binary; elapsedMs = $mat.ensure.elapsedMs
    }
    $destSkill = Join-Path $projectDir '.opencode/skills/vbuilder/SKILL.md'
    $srcSkill = Join-Path $engine 'skills/agent-skills/skills/vbuilder/SKILL.md'
    $sameSkill = (Test-Path -LiteralPath $destSkill) -and ((Get-FileHash $destSkill -Algorithm SHA256).Hash -eq (Get-FileHash $srcSkill -Algorithm SHA256).Hash)
    Add-Step 'skill-bytes-match' $sameSkill @{ dest = $destSkill }

    $bin = [string]$mat.ensure.binary
    $commit1 = [string]$mat.ensure.commit

    # 2. Repeat ensure without explicit RepoDir overrides -> cache hit, action=current, clean tree.
    $en2 = @(& "$engine/tools/ensure-vbuilder.ps1" -Action Ensure -EngineRoot $engine -RepoDir $RepoDir -RepoUrl $RepoUrl -Branch $Branch)
    $e2 = $en2[-1] | ConvertFrom-Json -DateKind String
    Add-Step 'repeat-ensure-cached-clean' ($e2.ok -and $e2.action -eq 'current' -and -not $e2.dirty -and $e2.buildCached) @{
        action = $e2.action; buildCached = $e2.buildCached; dirty = $e2.dirty; elapsedMs = $e2.elapsedMs
    }

    # 3. Deterministic mesh_hash across two runs of the same vbuilder-pipe program (compare parsed mesh_hash, not elapsed_ms).
    $demo = Join-Path $projectDir 'demo.vbuilder'
    $demoSrc = @'
# vbuilder-pipe acceptance fixture (canonical docs/spec.md grammar)
units("mm")
let base = box(width=10, depth=8, height=4) |> material("steel")
part "body" = base |> translate(dx=1, dy=0, dz=2) |> material("steel")
check watertight, min_volume=100
'@
    [IO.File]::WriteAllText($demo, $demoSrc + "`n", [Text.UTF8Encoding]::new($false))
    $j1 = Invoke-Bin $bin @('eval', $demo, '--json') $projectDir
    $j2 = Invoke-Bin $bin @('eval', $demo, '--json') $projectDir
    $mh1 = ''; $mh2 = ''; $bmin = ''
    try {
        $o1 = $j1.text.Trim() | ConvertFrom-Json -DateKind String
        $o2 = $j2.text.Trim() | ConvertFrom-Json -DateKind String
        $mh1 = [string]$o1.parts.body.mesh_hash; $mh2 = [string]$o2.parts.body.mesh_hash
        $bmin = ($o1.parts.body.bbox_min -join ',')
    } catch {}
    Add-Step 'eval-deterministic-json' ($j1.exit -eq 0 -and $j2.exit -eq 0 -and $mh1.Length -gt 0 -and $mh1 -eq $mh2 -and $bmin -eq '-4,-4,0') @{ exit1 = $j1.exit; mh1 = $mh1; mh2 = $mh2; bbox_min = $bmin; sample = $j1.text.Substring(0, [Math]::Min(300, $j1.text.Length)) }

    # 4. Trace JSON, stage trace fields, and partial trace with --dump-dir.
    $dumpDir = Join-Path $projectDir 'trace-dump'
    $tr = Invoke-Bin $bin @('trace', $demo, '--json', '--until-stage', '1', '--dump-dir', $dumpDir) $projectDir
    $trStages = 0
    try { $trObj = $tr.text.Trim() | ConvertFrom-Json -DateKind String; $trStages = @($trObj.stages).Count } catch {}
    $dumpObjs = @(Get-ChildItem -LiteralPath $dumpDir -Filter '*.obj' -ErrorAction SilentlyContinue).Count
    Add-Step 'trace-json-and-dump' ($tr.exit -eq 0 -and $trStages -ge 1 -and $dumpObjs -ge 1) @{
        exit = $tr.exit; stages = $trStages; dumpedObj = $dumpObjs; sample = $tr.text.Substring(0, [Math]::Min(300, $tr.text.Length))
    }

    # 4b. verify --json deterministic mesh_hash across two runs.
    $v1 = Invoke-Bin $bin @('verify', $demo, '--json') $projectDir
    $v2 = Invoke-Bin $bin @('verify', $demo, '--json') $projectDir
    $vHash1 = ''; $vHash2 = ''
    try { $vHash1 = [string](($v1.text.Trim() | ConvertFrom-Json -DateKind String).mesh_hash); $vHash2 = [string](($v2.text.Trim() | ConvertFrom-Json -DateKind String).mesh_hash) } catch {}
    Add-Step 'verify-mesh-hash-deterministic' ($v1.exit -eq 0 -and $v2.exit -eq 0 -and $vHash1.Length -gt 0 -and $vHash1 -eq $vHash2) @{
        exit1 = $v1.exit; hash1 = $vHash1; sample = $v1.text.Substring(0, [Math]::Min(300, $v1.text.Length))
    }

    # 5. Failing check must exit non-zero with machine-readable code/hint and line info.
    $bad = Join-Path $projectDir 'bad.vbuilder'
    [IO.File]::WriteAllText($bad, "part `"a`" = box(width=1, depth=1, height=1)`ncheck min_volume=999`n", [Text.UTF8Encoding]::new($false))
    $bf = Invoke-Bin $bin @('verify', $bad, '--json') $projectDir
    if ($bf.exit -eq 0) { $bf = Invoke-Bin $bin @('eval', $bad, '--json') $projectDir }
    Add-Step 'check-failure-nonzero-structured' ($bf.exit -ne 0 -and ($bf.text -match 'min_volume|E_' -or $bf.text -match 'hint|line')) @{
        exit = $bf.exit; sample = $bf.text.Substring(0, [Math]::Min(500, $bf.text.Length))
    }

    # 6. Export GLB and read back via inspect.
    $glb = Join-Path $projectDir 'demo.glb'
    $cv = Invoke-Bin $bin @('convert', $demo, '-o', $glb) $projectDir
    $glbMagic = $false
    if (Test-Path -LiteralPath $glb) {
        $bytes = [IO.File]::ReadAllBytes($glb)
        $glbMagic = ($bytes.Length -gt 20 -and $bytes[0] -eq 0x67 -and $bytes[1] -eq 0x6C -and $bytes[2] -eq 0x54 -and $bytes[3] -eq 0x46)
    }
    $ins = Invoke-Bin $bin @('inspect', $glb, '--json') $projectDir
    Add-Step 'glb-export-and-inspect' ($cv.exit -eq 0 -and $glbMagic -and $ins.exit -eq 0) @{
        convertExit = $cv.exit; glbMagic = $glbMagic; inspectExit = $ins.exit; convertSample = $cv.text.Substring(0, [Math]::Min(300, $cv.text.Length))
    }

    # 7. MCP stdio NDJSON smoke: initialize + tools/list, clean JSON-only stdout, exit 0 on EOF.
    $mcpOut = @(
        '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"be-e2e","version":"1"}}}'
        '{"jsonrpc":"2.0","method":"notifications/initialized"}'
        '{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{}}'
    ) | & $bin mcp 2>$null
    $mcpLines = @($mcpOut | Where-Object { "$_".Trim().Length -gt 0 })
    $mcpAllJson = ($mcpLines.Count -ge 2)
    foreach ($l in $mcpLines) { try { $null = ("$l" | ConvertFrom-Json -DateKind String) } catch { $mcpAllJson = $false } }
    $mcpText = ($mcpLines -join "`n")
    Add-Step 'mcp-stdio-smoke' ($mcpAllJson -and $mcpText -match '"tools"') @{ count = $mcpLines.Count; sample = $mcpText.Substring(0, [Math]::Min(400, $mcpText.Length)) }

    $result.commit = $commit1
    $result.ok = $true
} catch {
    $result.error = $_.Exception.Message
} finally {
    if (-not $KeepCheckout) {
        if ($createdTmpRoot -and (Test-Path -LiteralPath $tmpRoot)) {
            Remove-Item -LiteralPath $tmpRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
        if (-not $explicitRepoDir -and (Test-Path -LiteralPath $RepoDir)) {
            Remove-Item -LiteralPath $RepoDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
    Save-Result
}
$result | ConvertTo-Json -Compress -Depth 8
if (-not $result.ok) { exit 1 }
exit 0
