#requires -Version 7.7
# Strict headless gates for the independent core and optional StoryBridge package.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '../scripts/guard.ps1')
$wang = Get-Wang
if ((@(Invoke-BeProcess $wang @('--version') -TimeoutSeconds 30) -join "`n").Trim() -cne 'wang 1.0.11') { throw 'Expected Wang 1.0.11' }
$pkg = (Resolve-Path (Join-Path $PSScriptRoot '../packages/BlackEngine-DialogueManager')).Path
$summary = [ordered]@{ package='BlackEngine-DialogueManager'; core=$null; bridge=$null; ok=$false }
$beforeCwang = $env:CWANG
try {
    $env:CWANG = '0'
    foreach ($gate in @(
        @{ id='core'; root=$pkg; test='tests/Lib.test.wang'; count=11 },
        @{ id='bridge'; root=(Join-Path $pkg 'bridge'); test='tests/StoryBridge.test.wang'; count=4 }
    )) {
        Push-Location -LiteralPath $gate.root
        try {
            $lock = $null
            if ($gate.id -eq 'bridge') {
                $lock = (Get-FileHash -Algorithm SHA256 -LiteralPath 'wang.lock').Hash.ToLowerInvariant()
                if ($lock -cne '8d945a4f6944b16f3bb29d798bffc46281fb8c58178e093daa08b125bb5f8db7') { throw 'Unexpected bridge lock' }
                $null = @(Invoke-BeProcess $wang @('get','.') -TimeoutSeconds 120)
                if ((Get-FileHash -Algorithm SHA256 -LiteralPath 'wang.lock').Hash.ToLowerInvariant() -cne $lock) { throw 'Bridge lock changed' }
            }
            $strict = ((@(Invoke-BeProcess $wang @('check','.','--ownership','--json') -TimeoutSeconds 120) -join "`n") | ConvertFrom-Json)
            if (!$strict.ok -or $strict.ownership -cne 'strict' -or $null -eq $strict.diagnostics -or $strict.diagnostics.Count -ne 0) { throw "Strict ownership refused: $($gate.id)" }
            $result = [ordered]@{ strict=$strict; source=$null; wbc=$null; native=$null }
            foreach ($mode in @('source','wbc')) {
                $argsList = @('test',$gate.test,'--strict','-j1','--result-json')
                if ($mode -eq 'wbc') { $argsList += '--wbc' }
                $r = ((@(Invoke-BeProcess $wang $argsList -TimeoutSeconds 180) -join "`n") | ConvertFrom-Json)
                $c = $r.counts
                foreach ($key in @('failed','skipped','unsupported','files','passed','total')) {
                    if ($null -eq $c.PSObject.Properties[$key]) { throw "Missing $mode count $key" }
                }
                if ($c.failed -ne 0 -or $c.skipped -ne 0 -or $c.unsupported -ne 0 -or $c.files -ne 1 -or $c.passed -ne $gate.count -or $c.total -ne $gate.count) { throw "$mode scope mismatch: $($gate.id)" }
                $result[$mode] = $c
            }
            $native = (@(Invoke-BeProcess $wang @('test',$gate.test,'--strict','-j1','--native') -TimeoutSeconds 300) -join "`n").Trim()
            if ($native -cne "native: $($gate.count) passed, 0 failed, 0 unsupported, 1 file(s)") { throw "Native scope mismatch: $($gate.id)" }
            $result.native = $native
            if ($lock -and (Get-FileHash -Algorithm SHA256 -LiteralPath 'wang.lock').Hash.ToLowerInvariant() -cne $lock) { throw 'Bridge lock changed' }
            $summary[$gate.id] = $result
        } finally { Pop-Location }
    }
    $summary.ok = $true
    ConvertTo-Json -Compress -Depth 8 -InputObject $summary
} finally { $env:CWANG = $beforeCwang }
