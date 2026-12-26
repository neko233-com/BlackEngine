#requires -Version 7.7
# Verification for the built-in BlackEngine-agent-skills module integration:
# registry, built-in snapshot, vendored CLI, import/verify/update, opt-out and desktop plans.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path $PSScriptRoot -Parent
. "$root/scripts/guard.ps1"
$be = Join-Path $PSScriptRoot 'be.ps1'
$defaultSkills = Join-Path $PSScriptRoot 'default-skills.ps1'
$syncScript = Join-Path $PSScriptRoot 'sync-agent-skills.ps1'
$base = Join-Path $root ('build/agent-skills-tests/' + [Guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($base)
$passed = 0
$notes = @()

function Invoke-Be([string[]]$CliArgs, [int]$ExpectedExit = 0) {
    $lines = @(& pwsh -NoProfile -NonInteractive -File $be @CliArgs 2>&1 | ForEach-Object { [string]$_ })
    $code = $LASTEXITCODE
    if ($code -ne $ExpectedExit) { throw "be $($CliArgs -join ' ') exited $code (expected $ExpectedExit): $($lines -join ' | ')" }
    $json = @($lines | Where-Object { $_.Trim().StartsWith('{') }) | Select-Object -Last 1
    if (!$json) { return $null }
    return $json | ConvertFrom-Json -AsHashtable -DateKind String
}
function Invoke-DefaultSkills([string[]]$CliArgs, [int]$ExpectedExit = 0) {
    $lines = @(& pwsh -NoProfile -NonInteractive -File $defaultSkills @CliArgs 2>&1 | ForEach-Object { [string]$_ })
    $code = $LASTEXITCODE
    if ($code -ne $ExpectedExit) { throw "default-skills $($CliArgs -join ' ') exited $code (expected $ExpectedExit): $($lines -join ' | ')" }
    $json = @($lines | Where-Object { $_.Trim().StartsWith('{') }) | Select-Object -Last 1
    if (!$json) { return $null }
    return $json | ConvertFrom-Json -AsHashtable -DateKind String
}
function Assert-True($Condition, [string]$Message) { if (!$Condition) { throw "Assertion failed: $Message" } }

try {
    # 1. Registry and built-in snapshot.
    $registry = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'agent-skills.json') -Raw | ConvertFrom-Json -AsHashtable -DateKind String
    Assert-True ($registry.format -ceq 'be.agent-skills-module/1' -and $registry.enabled -eq $true -and $registry.url -like '*BlackEngine-agent-skills*') 'registry'
    $snapRoot = Join-Path $root 'skills/agent-skills'
    $snapMod = Get-Content -LiteralPath (Join-Path $snapRoot 'module.json') -Raw | ConvertFrom-Json -AsHashtable -DateKind String
    $snapCat = Get-Content -LiteralPath (Join-Path $snapRoot 'catalog.json') -Raw | ConvertFrom-Json -AsHashtable -DateKind String
    Assert-True ($snapMod.packs.Count -eq 1 -and $snapMod.packs[0].id -ceq 'core') 'snapshot has core pack only'
    Assert-True ($snapCat.skillCount -ge 53 -and $snapCat.skills.Count -eq $snapCat.skillCount) 'snapshot catalog'
    foreach ($rel in 'skills/vbuilder/SKILL.md', 'skills/using-blackengine-skills/SKILL.md', 'skills/blackengine-art-spec/SKILL.md', 'skills/blackengine-audio-spec/SKILL.md', 'skills/blackengine-art-spec/scripts/check-art-spec.ps1', 'skills/blackengine-audio-spec/scripts/check-audio-spec.ps1', 'skills/game-creator/SKILL.md', 'skills/device-adaptation/SKILL.md', 'skills/chinese-game-copy/SKILL.md') {
        Assert-True (Test-Path -LiteralPath (Join-Path $snapRoot $rel) -PathType Leaf) "snapshot missing $rel"
    }
    Assert-True (!(Test-Path -LiteralPath (Join-Path $snapRoot 'skills/shader-basics'))) 'godot pack must stay out of built-in snapshot'
    $cliFiles = @('main.wang', 'Util.wang', 'Hash.wang', 'Catalog.wang', 'Project.wang')
    foreach ($f in $cliFiles) { Assert-True (Test-Path -LiteralPath (Join-Path $root "tools/agent-skills-cli/src/$f") -PathType Leaf) "vendored CLI missing $f" }
    $passed += 4

    # 2. Snapshot sync check against the module checkout when present.
    $moduleSibling = Join-Path (Split-Path -Parent $root) 'BlackEngine-agent-skills'
    if (Test-Path -LiteralPath (Join-Path $moduleSibling 'module.json')) {
        $lines = @(& pwsh -NoProfile -File $syncScript -Check 2>&1 | ForEach-Object { [string]$_ })
        if ($LASTEXITCODE -ne 0) { throw "sync-agent-skills -Check failed: $($lines -join ' | ')" }
        $sync = ($lines | Where-Object { $_.Trim().StartsWith('{') } | Select-Object -Last 1) | ConvertFrom-Json -AsHashtable -DateKind String
        Assert-True ($sync.ok -and $sync.mismatches.Count -eq 0) 'snapshot mirrors module'
    } else {
        $notes += 'module sibling checkout not present; sync -Check skipped'
    }
    $passed += 1

    # 3. be skill list with built-in snapshot.
    $list = Invoke-Be @('skill', 'list', '--builtin')
    Assert-True ($list.schema -ceq 'blackengine.default-skills/1' -and $list.source -ceq 'builtin' -and $list.skillCount -ge 53) "builtin list: $($list.skillCount)"
    Assert-True ($list.skills.id -contains 'vbuilder' -and $list.skills.id -contains 'blackengine-art-spec' -and $list.skills.id -contains 'blackengine-audio-spec') 'builtin list skills'
    $passed += 1

    # 4. Built-in import + verify + legacy materialize alias.
    $p1 = Join-Path $base 'p1'
    [void][IO.Directory]::CreateDirectory($p1)
    $imp = Invoke-Be @('skill', 'import', $p1, '--builtin', '--agents', 'universal', '--skip-vbuilder')
    Assert-True ($imp.ok -and $imp.counts.install -eq $list.skillCount -and $imp.module.version -ceq '0.1.0') 'builtin import'
    Assert-True (Test-Path -LiteralPath (Join-Path $p1 '.agents/skills/vbuilder/SKILL.md') -PathType Leaf) 'builtin import vbuilder file'
    $ver = Invoke-Be @('skill', 'verify', $p1)
    Assert-True ($ver.ok -and $ver.checked -eq $list.skillCount -and $ver.problems.Count -eq 0) 'verify builtin import'
    $p2 = Join-Path $base 'p2'
    [void][IO.Directory]::CreateDirectory($p2)
    $mat = Invoke-DefaultSkills @('-Action', 'Materialize', '-Project', $p2, '-Offline', '-SkipVBuilderEnsure')
    Assert-True ($mat.ok -and $mat.ensure -eq $null -and (Test-Path -LiteralPath (Join-Path $p2 '.opencode/skills/vbuilder/SKILL.md') -PathType Leaf) -and (Test-Path -LiteralPath (Join-Path $p2 '.agents/skills/vbuilder/SKILL.md') -PathType Leaf)) 'offline materialize'
    $passed += 3

    # 5. Module delegation: import selected skills, check, update, opt-out.
    $p3 = Join-Path $base 'p3'
    [void][IO.Directory]::CreateDirectory($p3)
    $sel = Invoke-Be @('skill', 'import', $p3, '--skills', 'using-blackengine-skills,blackengine-art-spec', '--agents', 'universal,opencode,claude', '--offline', '--skip-vbuilder')
    Assert-True ($sel.ok -and $sel.dirs.Count -eq 3 -and $sel.counts.install -eq 6) "selected import: $($sel.counts | ConvertTo-Json -Compress)"
    $ver3 = Invoke-Be @('skill', 'verify', $p3)
    Assert-True ($ver3.ok -and $ver3.skills -eq 2 -and $ver3.checked -eq 6) 'selected verify'
    $chk = Invoke-Be @('skill', 'update', $p3, '--offline', '--check', '--skip-module')
    Assert-True ($chk.ok -and $chk.action -ceq 'check' -and $chk.upToDate -eq $true) 'check up to date'
    $upd = Invoke-Be @('skill', 'update', $p3, '--offline', '--force', '--skip-module')
    Assert-True ($upd.ok -and $upd.action -ceq 'update') 'update noop with module'
    $p4 = Join-Path $base 'p4'
    [void][IO.Directory]::CreateDirectory($p4)
    [IO.File]::WriteAllText((Join-Path $p4 'blackengine.project.json'), '{"format":"blackengine.project/1","agentSkills":false}')
    $off = Invoke-Be @('skill', 'import', $p4, '--offline', '--skip-vbuilder') 1
    Assert-True (!$off.ok -and ([string]$off.error) -match 'disabled') "agentSkills=false opt-out: $($off | ConvertTo-Json -Compress)"
    $passed += 3

    # 6. Desktop plans include the module inputs in Core and Full for all targets.
    foreach ($target in 'macos-arm64', 'windows-x64', 'linux-x64') {
        foreach ($profile in 'Core', 'Full') {
            $plan = & "$root/tools/desktop-distribution.ps1" -Target $target -Profile $profile | ConvertFrom-Json -AsHashtable -DateKind String
            foreach ($rel in 'tools/agent-skills.json', 'tools/ensure-agent-skills.ps1', 'tools/default-skills.ps1', 'skills/agent-skills/module.json', 'skills/agent-skills/skills/blackengine-art-spec/SKILL.md', 'skills/agent-skills/skills/blackengine-audio-spec/SKILL.md', 'tools/agent-skills-cli/src/main.wang') {
                Assert-True (($plan.files -ccontains $rel) -and ($plan.inputs -ccontains $rel)) "desktop plan missing $rel ($target $profile)"
            }
        }
    }
    $passed += 1

    [ordered]@{ ok = $true; passed = $passed; suite = 'agent-skills'; notes = @($notes) } | ConvertTo-Json -Compress -Depth 6
} finally {
    if (Test-Path -LiteralPath $base) { Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue }
    $parent = Split-Path $base -Parent
    if ((Test-Path -LiteralPath $parent) -and @(Get-ChildItem -LiteralPath $parent -Force).Count -eq 0) { Remove-Item -LiteralPath $parent -Force -ErrorAction SilentlyContinue }
}
