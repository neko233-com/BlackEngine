#requires -Version 7.7
# Verify local optional-library candidate fixes in isolated guard lease copies.
# Never mutates sibling library checkouts, their branches, tags, or the project's wang.lock.
param([switch]$WithTests, [switch]$StrictLibraryTests)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/../scripts/guard.ps1"
. "$PSScriptRoot/../scripts/build-cache.ps1"

$w = Get-Wang
$compilerSha = (Get-FileHash -LiteralPath $w -Algorithm SHA256).Hash.ToLowerInvariant()
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$opt = Join-Path $root 'examples/optional-gameplay'
$lockBefore = Get-BeSha256File (Join-Path $opt 'wang.lock')
$lease = New-BeRunCache
$homeBefore = $env:WANG_HOME
$siblingHashes = [ordered]@{}
$strict = [ordered]@{}
$tests = [ordered]@{}

try {
    $scratch = $lease.FullName
    $env:WANG_HOME = Join-Path $scratch 'home'
    [void][IO.Directory]::CreateDirectory($env:WANG_HOME)
    $tree = [ordered]@{
        wjson = 'wang-json'; input = 'BlackEngine-Input'; inventory = 'BlackEngine-Inventory'
        camera = 'BlackEngine-Camera2D'; tween = 'BlackEngine-Tween'
    }
    foreach ($id in $tree.Keys) {
        $src = Join-Path (Split-Path -Parent $root) $tree[$id]
        if (!(Test-Path -LiteralPath (Join-Path $src 'wang.toml') -PathType Leaf)) { throw "Missing sibling library: $src" }
        [void][IO.Directory]::CreateDirectory((Join-Path $scratch $id))
        Copy-Item (Join-Path $src 'src'), (Join-Path $src 'tests'), (Join-Path $src 'wang.toml') -Recurse -Destination (Join-Path $scratch $id)
        $rel = if ($id -eq 'wjson') { 'src/lib.wang' } else { 'src/Lib.wang' }
        $siblingHashes[$id] = (Get-FileHash -LiteralPath (Join-Path $src $rel) -Algorithm SHA256).Hash.ToLowerInvariant()
    }
    [void][IO.Directory]::CreateDirectory((Join-Path $scratch 'reward'))
    Copy-Item (Join-Path $opt 'src'), (Join-Path $opt 'tests'), (Join-Path $opt 'wang.toml') -Recurse -Destination (Join-Path $scratch 'reward')

    Push-Location -LiteralPath $root
    try {
        $relative = [IO.Path]::GetRelativePath($root, $scratch).Replace('\', '/')
        Invoke-BeProcess $w @('run', 'examples/optional-gameplay/tests/Selection.wang', '--', $relative, 'none', 'candidate') 60 | Out-Null
    } finally { Pop-Location }

    foreach ($id in @('wjson', 'input', 'inventory', 'camera', 'tween', 'reward')) {
        $entry = if ($id -eq 'wjson') { 'src/lib.wang' } elseif ($id -eq 'reward') { 'src/main.wang' } else { 'src/Lib.wang' }
        $dir = Join-Path $scratch $id
        Push-Location -LiteralPath $dir
        try {
            $null = Invoke-BeProcess $w @('check', $entry, '--ownership') 90
            $strict[$id] = $true
            if ($id -in @('input', 'inventory', 'camera', 'tween')) {
                $resOk = $true
                Push-Location -LiteralPath $dir
                try { $null = Invoke-BeProcess $w @('check', 'src/Resources.wang', '--ownership') 90 }
                catch { $resOk = $false } finally { Pop-Location }
                $strict["${id}:Resources"] = $resOk
            }
        } catch {
            $strict[$id] = $false
        } finally { Pop-Location }
    }

    $libraryTestStrict = [ordered]@{}
    if ($StrictLibraryTests) {
        foreach ($id in @('wjson', 'input', 'inventory', 'camera', 'tween')) {
            $libDir = Join-Path $scratch $id
            $testFiles = @(Get-ChildItem -LiteralPath (Join-Path $libDir 'tests') -Filter '*.test.wang' -File | Sort-Object Name)
            $okFiles = @(); $bad = [ordered]@{}
            foreach ($tf in $testFiles) {
                $trel = "tests/$($tf.Name)"
                Push-Location -LiteralPath $libDir
                $lines = [Collections.Generic.List[string]]::new()
                try {
                    Invoke-BeProcess $w @('check', $trel, '--ownership') 90 | ForEach-Object { $lines.Add([string]$_) }
                    $okFiles += $tf.Name
                } catch {
                    $errLines = @(($lines | Where-Object { $_ -match 'E_[A-Z_]+|error|Error' }) | Select-Object -First 6)
                    $bad[$tf.Name] = ($errLines -join ' | ')
                } finally { Pop-Location }
            }
            $libraryTestStrict[$id] = [ordered]@{ total = $testFiles.Count; strictPassed = $okFiles.Count; failures = $bad }
        }
    }

    Push-Location -LiteralPath (Join-Path $scratch 'reward')
    try {
        foreach ($name in 'ConfiguredReward', 'RewardReplay', 'Reward') {
            $tf = "tests/$name.test.wang"
            try {
                $null = Invoke-BeProcess $w @('check', $tf, '--ownership') 90
                $strict["reward:$name"] = $true
            } catch { $strict["reward:$name"] = $false }
            if ($WithTests) {
                $vm = (@(Invoke-BeProcess $w @('test', $tf, '--strict', '-j', '1') 180) -join "`n")
                $nat = (@(Invoke-BeProcess $w @('test', $tf, '--strict', '-j', '1', '--native', '--native-cache-dir', (Join-Path $scratch 'native-cache')) 240) -join "`n")
                $tests[$name] = [ordered]@{ vm = ($vm -split "`n" | Select-Object -Last 1); native = ($nat -split "`n" | Select-Object -Last 1) }
            }
        }
        $vmMain = @(Invoke-BeProcess $w @('run', 'src/main.wang') 90)
        $built = Invoke-BeBuildBin -Wang $w -Entry 'src/main.wang' -Root (Join-Path $scratch 'reward') -OutDir (Join-Path $scratch 'bin') -ExtraArgs @('--backend', 'native', '--no-plugins') -TimeoutSeconds 240 -SlotWaitSeconds 30
        $aotMain = @(Invoke-BeProcess $built.Exe.FullName @() 30)
    } finally { Pop-Location }

    if ($WithTests) {
        foreach ($id in $tree.Keys) {
            $libDir = Join-Path $scratch $id
            $testFiles = @(Get-ChildItem -LiteralPath (Join-Path $libDir 'tests') -Filter '*.test.wang' -File | Sort-Object Name)
            $pass = 0; $fail = @()
            foreach ($tf in $testFiles) {
                $trel = "tests/$($tf.Name)"
                Push-Location -LiteralPath $libDir
                try {
                    $null = Invoke-BeProcess $w @('test', $trel, '--strict', '-j', '1') 180
                    $null = Invoke-BeProcess $w @('test', $trel, '--strict', '-j', '1', '--native', '--native-cache-dir', (Join-Path $scratch 'native-cache')) 240
                    $pass++
                } catch { $fail += $trel } finally { Pop-Location }
            }
            $tests[$id] = [ordered]@{ files = $testFiles.Count; vmNativePassed = $pass; failed = $fail }
        }
    }

    $vmJoined = ($vmMain -join ' ').Trim()
    $aotJoined = ($aotMain -join ' ').Trim()
    $allStrict = (@($strict.Values | Where-Object { $_ -eq $false }).Count -eq 0)
    [ordered]@{
        schema = 'blackengine.optional-candidates/1'
        compilerSha256 = $compilerSha
        lockUnchanged = ((Get-BeSha256File (Join-Path $opt 'wang.lock')) -ceq $lockBefore)
        strictPassed = $strict
        strictAllPassed = $allStrict
        libraryTestStrict = $libraryTestStrict
        mainVm = $vmJoined
        mainAot = $aotJoined
        mainParity = ($vmJoined -ceq $aotJoined -and $aotJoined -match 'reward=collected cards=2')
        siblingEntryHashes = $siblingHashes
        tests = $tests
    } | ConvertTo-Json -Compress -Depth 8
} finally {
    $env:WANG_HOME = $homeBefore
    Close-BeRunCache $lease
}
