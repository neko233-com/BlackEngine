#requires -Version 7.7
# Headless verification for the bundled vbuilder default skill and sibling git auto-pull.
# All fixture repositories live under BlackEngine/build/ (never system temp directories).
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path $PSScriptRoot -Parent
. "$root/scripts/guard.ps1"

$ensureScript = Join-Path $PSScriptRoot 'ensure-vbuilder.ps1'
$skillsScript = Join-Path $PSScriptRoot 'default-skills.ps1'
$beScript = Join-Path $PSScriptRoot 'be.ps1'
$base = Join-Path $root ('build/vbuilder-skill-tests/' + [Guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($base)

function Refuse([scriptblock]$Run, [string]$Pattern) {
    try { $null = & $Run } catch {
        if ($_.Exception.Message -notmatch $Pattern) { throw "Unexpected error (wanted $Pattern): $($_.Exception.Message)" }
        return
    }
    throw "Expected refusal matching: $Pattern"
}
function Invoke-GitRaw([string]$Dir, [string[]]$GitArgs) {
    Push-Location -LiteralPath $Dir
    $lines = [Collections.Generic.List[string]]::new()
    try {
        Invoke-BeProcess -FilePath $gitExe -ArgumentList $GitArgs -TimeoutSeconds 120 -SlotWaitSeconds 30 | ForEach-Object { $lines.Add([string]$_) }
        return @($lines)
    } catch {
        throw "fixture git $($GitArgs -join ' ') in ${Dir}: $($_.Exception.Message)`n$($lines -join "`n")"
    } finally { Pop-Location }
}
function Invoke-PwshFile([string]$Script, [string[]]$ScriptArgs, [int]$Timeout = 180) {
    $pwshBin = Join-Path $PSHOME $(if ($IsWindows) { 'pwsh.exe' } else { 'pwsh' })
    return @(Invoke-BeProcess -FilePath $pwshBin -ArgumentList (@('-NoProfile', '-NonInteractive', '-File', $Script) + $ScriptArgs) -TimeoutSeconds $Timeout -SlotWaitSeconds 30)
}
function Write-FixtureSource([string]$Dir, [string]$Token) {
    [void][IO.Directory]::CreateDirectory((Join-Path $Dir 'src'))
    @"
[package]
name = "vbuilder"
version = "0.1.0"
entry = "src/main.wang"
"@ | Set-Content -LiteralPath (Join-Path $Dir 'wang.toml') -Encoding utf8NoBOM
    "fn main() {`n    Io.Println(`"$Token`");`n}" | Set-Content -LiteralPath (Join-Path $Dir 'src/main.wang') -Encoding utf8NoBOM
    "/build/`n/.wang-tmp/`n" | Set-Content -LiteralPath (Join-Path $Dir '.gitignore') -Encoding utf8NoBOM
}
function Convert-LastJson([object[]]$Output) {
    $lines = @($Output | Where-Object { $_ -is [string] -and $_.Trim().StartsWith('{') })
    if (!$lines.Count) { throw "No JSON output: $($Output -join ' ')" }
    return $lines[-1] | ConvertFrom-Json -DateKind String
}

$gitExe = (Get-Command git -CommandType Application -ErrorAction Stop).Source
$passed = 0
try {
    # 1. Bundled registry, materialized repo skill, desktop Core/Full plan coverage.
    $list = Convert-LastJson -Output (Invoke-PwshFile $beScript @('skill', 'list'))
    if ($list.schema -cne 'blackengine.default-skills/1' -or $list.skills.Count -ne 1 -or $list.skills[0].id -cne 'vbuilder') {
        throw 'be skill list mismatch'
    }
    $repoSkill = Join-Path $root '.opencode/skills/vbuilder/SKILL.md'
    if ((Get-FileHash -LiteralPath $repoSkill -Algorithm SHA256).Hash -ne (Get-FileHash -LiteralPath (Join-Path $root 'skills/vbuilder/SKILL.md') -Algorithm SHA256).Hash) {
        throw 'BlackEngine .opencode default vbuilder skill is out of sync'
    }
    $beText = [IO.File]::ReadAllText($beScript)
    foreach ($token in @('"skill"', '"vbuilder"', 'ensure-vbuilder.ps1', 'default-skills.ps1')) {
        if (!$beText.Contains($token)) { throw "be.ps1 missing wiring: $token" }
    }
    foreach ($target in @('macos-arm64', 'windows-x64', 'linux-x64')) {
        foreach ($profile in @('Core', 'Full')) {
            $plan = & "$root/tools/desktop-distribution.ps1" -Action Plan -Target $target -Profile $profile | ConvertFrom-Json -DateKind String
            foreach ($rel in @('skills/vbuilder/SKILL.md', 'tools/ensure-vbuilder.ps1', 'tools/default-skills.ps1')) {
                if ($rel -cnotin $plan.files -or $rel -cnotin $plan.inputs) { throw "Desktop $profile $target missing $rel" }
            }
        }
    }
    $passed += 3

    # 2. Local bare git remote fixture.
    $work = Join-Path $base 'engine'
    $remoteSrc = Join-Path $base 'remote-src'
    $bare = Join-Path $base 'remote.git'
    [void][IO.Directory]::CreateDirectory($work)
    Write-FixtureSource $remoteSrc 'vbuilder-fixture-v1'
    Invoke-GitRaw $remoteSrc @('init', '--initial-branch=main') | Out-Null
    Invoke-GitRaw $remoteSrc @('config', 'user.email', 'test@blackengine.local') | Out-Null
    Invoke-GitRaw $remoteSrc @('config', 'user.name', 'BlackEngine Test') | Out-Null
    Invoke-GitRaw $remoteSrc @('add', '.') | Out-Null
    Invoke-GitRaw $remoteSrc @('commit', '-m', 'v1') | Out-Null
    Invoke-GitRaw $base @('clone', '--bare', $remoteSrc, $bare) | Out-Null
    $expectedRepo = Join-Path $base 'vbuilder'

    # 2a. First Ensure clones sibling ../vbuilder and builds native CLI.
    $raw1 = & $ensureScript -EngineRoot $work -RepoUrl $bare
    $r1 = Convert-LastJson -Output $raw1
    if ($r1.action -cne 'cloned' -or $r1.repoDir -cne $expectedRepo -or !$r1.siblingOfEngine -or !$r1.built -or !$r1.smoke -or $r1.dirty) {
        throw "First ensure mismatch: $($r1 | ConvertTo-Json -Compress)"
    }
    $probeOut = @(Invoke-BeProcess -FilePath $r1.binary -ArgumentList @('spec') -TimeoutSeconds 30)
    if (($probeOut -join "`n") -notmatch 'vbuilder-fixture-v1') { throw "Unexpected binary smoke output: $($probeOut -join ' ')" }
    $passed++

    # 2b. Second Ensure hits build cache and stays at same commit.
    $raw2 = & $ensureScript -EngineRoot $work -RepoUrl $bare
    $r2 = Convert-LastJson -Output $raw2
    if ($r2.action -cne 'current' -or !$r2.buildCached -or $r2.commit -cne $r1.commit -or $r2.pulled) {
        throw "Second ensure did not reuse cache/commit: $($r2 | ConvertTo-Json -Compress)"
    }
    $passed++

    # 2c. Remote new commit -> clean main fast-forwards automatically.
    Write-FixtureSource $remoteSrc 'vbuilder-fixture-v2'
    Invoke-GitRaw $remoteSrc @('add', 'src/main.wang') | Out-Null
    Invoke-GitRaw $remoteSrc @('commit', '-m', 'v2') | Out-Null
    Invoke-GitRaw $remoteSrc @('push', $bare, 'main') | Out-Null
    $raw3 = & $ensureScript -EngineRoot $work -RepoUrl $bare
    $r3 = Convert-LastJson -Output $raw3
    if (!$r3.pulled -or $r3.action -cne 'pulled' -or $r3.commit -eq $r1.commit) { throw "Fast-forward pull failed: $($r3 | ConvertTo-Json -Compress)" }
    $probe3 = @(Invoke-BeProcess -FilePath $r3.binary -ArgumentList @('spec') -TimeoutSeconds 30)
    if (($probe3 -join "`n") -notmatch 'vbuilder-fixture-v2') { throw 'Pulled binary was not rebuilt with v2 source' }
    $passed++

    # 2d. Dirty worktree: never overwrite local edits, never pull.
    [IO.File]::AppendAllText((Join-Path $expectedRepo 'src/main.wang'), "// local dirty marker`n")
    Write-FixtureSource $remoteSrc 'vbuilder-fixture-v3'
    Invoke-GitRaw $remoteSrc @('add', 'src/main.wang') | Out-Null
    Invoke-GitRaw $remoteSrc @('commit', '-m', 'v3') | Out-Null
    Invoke-GitRaw $remoteSrc @('push', $bare, 'main') | Out-Null
    $raw4 = & $ensureScript -EngineRoot $work -RepoUrl $bare -NoBuild
    $r4 = Convert-LastJson -Output $raw4
    if ($r4.pulled -or $r4.note -cne 'dirty-worktree-pull-skipped' -or !$r4.dirty -or $r4.commit -cne $r3.commit) {
        throw "Dirty worktree protection failed: $($r4 | ConvertTo-Json -Compress)"
    }
    if (([IO.File]::ReadAllText((Join-Path $expectedRepo 'src/main.wang'))) -notmatch 'local dirty marker') { throw 'Local dirty edit was lost' }
    Invoke-GitRaw $expectedRepo @('checkout', '--', 'src/main.wang') | Out-Null
    $passed++

    # 2e. Branch mismatch: do not switch or pull.
    Invoke-GitRaw $expectedRepo @('switch', '-c', 'dev') | Out-Null
    $raw5 = & $ensureScript -EngineRoot $work -RepoUrl $bare -NoBuild
    $r5 = Convert-LastJson -Output $raw5
    if ($r5.pulled -or $r5.branch -cne 'dev' -or $r5.note -cne 'branch-dev-pull-skipped') { throw "Branch switch protection failed: $($r5 | ConvertTo-Json -Compress)" }
    Invoke-GitRaw $expectedRepo @('switch', 'main') | Out-Null
    $passed++

    # 2f. Refusals: wrong origin, path inside BlackEngine, gitfile (.git file = worktree/submodule), offline missing repo.
    Refuse { & $ensureScript -EngineRoot $work -RepoUrl 'https://github.com/neko233-com/not-vbuilder.git' -NoBuild -NoPull } 'Refusing unexpected vbuilder origin'
    Refuse { & $ensureScript -EngineRoot $work -RepoDir (Join-Path $work 'nested-vbuilder') -RepoUrl $bare -NoBuild -NoPull } 'must be independent of'
    $gitfileDir = Join-Path $base 'gitfile-repo'
    [void][IO.Directory]::CreateDirectory($gitfileDir)
    Set-Content -LiteralPath (Join-Path $gitfileDir '.git') -Value 'gitdir: /elsewhere/.git' -Encoding utf8NoBOM
    Refuse { & $ensureScript -EngineRoot $work -RepoDir $gitfileDir -RepoUrl $bare -Action Verify } 'independent standalone git checkout'
    Refuse { & $ensureScript -EngineRoot $work -RepoDir (Join-Path $base 'absent') -RepoUrl $bare -Offline -NoBuild } 'offline/verify mode'
    $passed += 4

    # 3. Default skills materializer: Offline copy never fetches; online materialize auto-pulls git repo into sibling.
    $projOffline = Join-Path $base 'proj-offline'
    [void][IO.Directory]::CreateDirectory($projOffline)
    $mOff = Convert-LastJson -Output (& $skillsScript -Action Materialize -Project $projOffline -Offline)
    if (!$mOff.ok -or $null -ne $mOff.ensure -or !(Test-Path -LiteralPath (Join-Path $projOffline '.opencode/skills/vbuilder/SKILL.md') -PathType Leaf)) {
        throw 'Offline materialize mismatch'
    }
    $projOnline = Join-Path $base 'proj-online'
    $customSiblingRoot = Join-Path $base 'online-parent'
    $fakeEngineOnline = Join-Path $customSiblingRoot 'fake-engine'
    [void][IO.Directory]::CreateDirectory("$projOnline")
    [void][IO.Directory]::CreateDirectory((Join-Path $fakeEngineOnline 'skills/vbuilder'))
    Copy-Item -LiteralPath (Join-Path $root 'skills/vbuilder/SKILL.md') -Destination (Join-Path $fakeEngineOnline 'skills/vbuilder/SKILL.md') -Force
    $onlineRepo = Join-Path $customSiblingRoot 'vbuilder'
    $mOn = Convert-LastJson -Output (& $skillsScript -Action Materialize -EngineRoot $fakeEngineOnline -Project $projOnline -RepoUrl $bare)
    if (!$mOn.ok -or $null -eq $mOn.ensure -or $mOn.ensure.repoDir -cne $onlineRepo -or !(Test-Path -LiteralPath $onlineRepo/src/main.wang -PathType Leaf)) {
        throw "Online default-skill auto-pull failed: $($mOn | ConvertTo-Json -Compress -Depth 5)"
    }
    if (!(Test-Path -LiteralPath (Join-Path $projOnline '.opencode/skills/vbuilder/SKILL.md') -PathType Leaf)) { throw 'Online materialize missing skill' }
    $passed += 2

    # 4. be.ps1 materialize --offline and be vbuilder forwarding on default engine root (offline fixture path via explicit flags).
    $projBe = Join-Path $base 'proj-be'
    [void][IO.Directory]::CreateDirectory($projBe)
    $beOut = Convert-LastJson -Output (Invoke-PwshFile $beScript @('skill', 'materialize', $projBe, '--offline'))
    if (!$beOut.ok -or !(Test-Path -LiteralPath (Join-Path $projBe '.opencode/skills/vbuilder/SKILL.md') -PathType Leaf)) { throw 'be skill materialize failed' }
    $passed++

    # 5. Existing Windows release plan and desktop distribution plans stay consistent.
    Invoke-PwshFile (Join-Path $root 'tools/test-windows-release.ps1') @() 120 | Out-Null
    $passed++

    [ordered]@{ ok = $true; passed = $passed; suite = 'vbuilder-default-skill' } | ConvertTo-Json -Compress
} finally {
    if (Test-Path -LiteralPath $base) { Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue }
}
