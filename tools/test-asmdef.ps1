#requires -Version 7.5
# End-to-end tests for `be asmdef` (validate gate + reachability prune).
# Fixtures live in a throwaway run-cache dir; the CLI is read-only, so the
# fixture directory must gain no sidecar or generated files.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
$be = "$PSScriptRoot/be.ps1"
$rejections = 0

function Write-Utf8([string]$Path, [string]$Text) {
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Path))
    [IO.File]::WriteAllText($Path, $Text, [Text.UTF8Encoding]::new($false))
}
function Invoke-Be([string[]]$Arguments) {
    $raw = @(& $be @Arguments)
    if ($raw.Count -ne 1) { throw "Expected one JSON line, got $($raw.Count): $($raw -join ' | ')" }
    return ($raw[0] | ConvertFrom-Json -DateKind String)
}
function Assert-True([bool]$Condition, [string]$Message) { if (!$Condition) { throw $Message } }
function Assert-Fails([scriptblock]$Case, [string]$Pattern) {
    try { $null = & $Case } catch {
        if ($_.Exception.Message -notmatch $Pattern) { throw "Wrong rejection: $($_.Exception.Message)" }
        $script:rejections++
        return
    }
    throw "Accepted invalid asmdef input: $Pattern"
}

$run = New-BeRunCache
try {
    $root = $run.FullName

    # Case A: clean graph — validate passes, unreferenced leaf listed as a module.
    $a = Join-Path $root 'ok'
    Write-Utf8 "$a/be.asmdef" "name: be`nreferences: core`n"
    Write-Utf8 "$a/core.asmdef" "name: core`nreferences: be_math`n"
    Write-Utf8 "$a/be_math.asmdef" "name: be_math`n"
    Write-Utf8 "$a/tilemap.asmdef" "name: tilemap`n"

    $va = Invoke-Be @('asmdef', 'validate', $a)
    Assert-True ($va.format -ceq 'blackengine.asmdef/1' -and $va.action -ceq 'validate' -and $va.ok -eq $true) "Wrong validate envelope: $($va | ConvertTo-Json -Compress)"
    Assert-True ($va.modules -eq 4 -and $va.files -eq 4 -and $va.errors.Count -eq 0) "Wrong validate counts: $($va | ConvertTo-Json -Compress)"

    # Case B: platform include/exclude + define constraints.
    $b = Join-Path $root 'platform'
    Write-Utf8 "$b/winonly.asmdef" "name: winonly`ndefineConstraints: UNITY_EDITOR`n[platforms]`ninclude: windows`nexclude: web`n"

    $vb = Invoke-Be @('asmdef', 'validate', $b, '--platform', 'windows', '--define', 'UNITY_EDITOR')
    Assert-True ($vb.ok -eq $true) "Platform/define happy path rejected: $($vb | ConvertTo-Json -Compress)"
    Assert-Fails { Invoke-Be @('asmdef', 'validate', $b, '--platform', 'android') } 'platform mismatch'
    Assert-Fails { Invoke-Be @('asmdef', 'validate', $b, '--platform', 'windows', '--define', 'OTHER') } 'define constraint'
    Assert-Fails { Invoke-Be @('asmdef', 'validate', $b, '--platform', 'web') } 'platform mismatch'

    # Case C: missing required reference + cycle are both reported by the gate.
    $c = Join-Path $root 'broken'
    Write-Utf8 "$c/app.asmdef" "name: app`nreferences: core, gone`n"
    Write-Utf8 "$c/core.asmdef" "name: core`nreferences: loop`n"
    Write-Utf8 "$c/loop.asmdef" "name: loop`nreferences: core`n"
    Assert-Fails { Invoke-Be @('asmdef', 'validate', $c) } 'missing reference'
    try { $null = Invoke-Be @('asmdef', 'validate', $c) } catch {
        Assert-True ($_.Exception.Message -match 'cycle') "Cycle not reported: $($_.Exception.Message)"
        $rejections++
    }

    # Case D: prune — disabled module overrides reference and stops transitive pull.
    $d = Join-Path $root 'prune'
    Write-Utf8 "$d/app.asmdef" "name: app`nreferences: tilemap, tween`n"
    Write-Utf8 "$d/be_math.asmdef" "name: be_math`n"
    Write-Utf8 "$d/tilemap.asmdef" "name: tilemap`nreferences: be_math`n"
    Write-Utf8 "$d/tween.asmdef" "name: tween`n"

    $pd = Invoke-Be @('asmdef', 'prune', $d, '--entries', 'app', '--disabled', 'tilemap')
    Assert-True ($pd.action -ceq 'prune' -and $pd.ok -eq $true) "Wrong prune envelope: $($pd | ConvertTo-Json -Compress)"
    Assert-True ($pd.stats.total -eq 4 -and $pd.stats.retained -eq 2 -and $pd.stats.excluded -eq 2 -and $pd.stats.disabled -eq 1) "Wrong prune stats: $($pd | ConvertTo-Json -Compress)"
    Assert-True (($pd.retained -contains 'app') -and ($pd.retained -contains 'tween')) "Wrong retained: $($pd.retained -join ',')"
    Assert-True (($pd.excluded -contains 'tilemap') -and ($pd.excluded -contains 'be_math')) "Wrong excluded: $($pd.excluded -join ',')"
    Assert-True ($pd.disabledHits.Count -eq 1 -and $pd.disabledHits[0] -ceq 'tilemap') "Wrong disabled hits: $($pd.disabledHits -join ',')"

    $pd2 = Invoke-Be @('asmdef', 'prune', $d, '--entries', 'app')
    Assert-True ($pd2.stats.retained -eq 4 -and $pd2.stats.excluded -eq 0 -and $pd2.stats.disabled -eq 0) "Unrestricted prune wrong: $($pd2 | ConvertTo-Json -Compress)"

    # Case E: malformed registrations — empty name and duplicate name are rejected.
    $e = Join-Path $root 'malformed'
    Write-Utf8 "$e/noname.asmdef" "root: Be.Root`n"
    Write-Utf8 "$e/dup.asmdef" "name: core`n"
    Write-Utf8 "$e/core.asmdef" "name: core`n"
    Assert-Fails { Invoke-Be @('asmdef', 'validate', $e) } 'name must not be empty'
    try { $null = Invoke-Be @('asmdef', 'validate', $e) } catch {
        Assert-True ($_.Exception.Message -match 'duplicate') "Duplicate not reported: $($_.Exception.Message)"
        $rejections++
    }

    # Case F: unknown / missing inputs fail non-zero without writing anything.
    $missing = Join-Path $root 'does-not-exist'
    Assert-Fails { Invoke-Be @('asmdef', 'prune', $missing, '--entries', 'app') } 'directory not found'
    Assert-Fails { Invoke-Be @('asmdef', 'frobnicate', $a) } 'unknown action'
    Assert-Fails { Invoke-Be @('asmdef', 'prune', $a) } '--entries'

    # Read-only guarantee: fixture tree still holds exactly the authored files.
    $leftover = @(Get-ChildItem -LiteralPath $root -Recurse -File | Where-Object { $_.Name -cne '.be-owner' })
    Assert-True ($leftover.Count -eq 15) "Expected 15 fixture files, got $($leftover.Count): $($leftover.Name -join ',')"

    [ordered]@{ format = 'blackengine.asmdef-test/1'; ok = $true; modules = $va.modules; rejections = $rejections } | ConvertTo-Json -Compress
} finally { Close-BeRunCache $run }
