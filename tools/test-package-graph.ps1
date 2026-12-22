#requires -Version 7.5
# Acceptance checks for tools/package-graph.ps1 (validated Wang dependency JSON).
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot
$tool = Join-Path $PSScriptRoot 'package-graph.ps1'
$checks = 0
function Assert-True([bool]$Condition, [string]$Message) {
    if (!$Condition) { throw "Assertion failed: $Message" }
    $script:checks += 1
}
function Invoke-Graph([string[]]$Arguments) {
    $out = & pwsh -NoProfile -File $tool @Arguments 2>&1
    return [pscustomobject]@{ Code = $LASTEXITCODE; Lines = @($out | ForEach-Object { "$_" }) }
}
Push-Location $root
try {
    $r = Invoke-Graph @('-Path','.')
    Assert-True ($r.Code -eq 0) "engine graph exit code $($r.Code): $($r.Lines -join ' ')"
    $json = ($r.Lines -join "`n") | ConvertFrom-Json -AsHashtable
    Assert-True ($json.format -ceq 'wang-package-graph/1') 'engine graph format'
    Assert-True ($json.ok -eq $true) 'engine graph ok'
    Assert-True ($json.graph.packages.Count -ge 1) 'engine packages'
    Assert-True ($json.graph.packages[0].name -ceq 'blackengine') 'base package name'
    Assert-True ($json.graph.modules.Count -gt 10) 'engine modules present'
    $ids = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($m in $json.graph.modules) { [void]$ids.Add($m.id) }
    Assert-True ($ids.Contains($json.graph.entry)) 'engine entry resolves'
    $broken = 0
    foreach ($m in $json.graph.modules) {
        foreach ($imp in $m.imports) { if (!$ids.Contains($imp.target)) { $broken += 1 } }
    }
    Assert-True ($broken -eq 0) 'engine imports resolve'

    $p = Invoke-Graph @('-Path','.','-Portable')
    Assert-True ($p.Code -eq 0) "portable graph exit code $($p.Code)"
    $pj = ($p.Lines -join "`n") | ConvertFrom-Json -AsHashtable
    Assert-True ($pj.ok -eq $true) 'portable graph ok'
    $portableId = {
        param($Ident)
        $r = if ($Ident.ContainsKey('root') -and $null -ne $Ident.root) { $Ident.root } else { '' }
        return $Ident.kind + '|' + $r + '|' + $Ident.file
    }
    $pids = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($m in $pj.graph.modules) { [void]$pids.Add((& $portableId $m.identity)) }
    $pbroken = 0
    foreach ($m in $pj.graph.modules) {
        foreach ($imp in $m.imports) {
            if ($null -eq $imp.target) { continue }
            if (!$pids.Contains((& $portableId $imp.target))) { $pbroken += 1 }
        }
    }
    Assert-True ($pbroken -eq 0) 'portable targets resolve'
    Assert-True ($pj.graph.modules.Count -eq $json.graph.modules.Count) 'portable module count matches'

    $d = Invoke-Graph @('-Path','.','-Declarations')
    Assert-True ($d.Code -eq 0) "declarations graph exit code $($d.Code)"
    $dj = ($d.Lines -join "`n") | ConvertFrom-Json -AsHashtable
    Assert-True ($dj.format -ceq 'wang-package-graph/declarations-1') 'declarations format'

    $lib = Invoke-Graph @('-Path','packages/i18n')
    Assert-True ($lib.Code -eq 0) "i18n graph exit code $($lib.Code): $($lib.Lines -join ' ')"
    $lj = ($lib.Lines -join "`n") | ConvertFrom-Json -AsHashtable
    Assert-True ($lj.ok -eq $true) 'i18n graph ok'
    Assert-True ($lj.graph.packages[0].name -ceq 'blackengine-i18n') 'i18n package name'
    Assert-True ($lj.graph.modules.Count -ge 1) 'i18n modules'

    $anim = Invoke-Graph @('-Path','packages/text-animation')
    Assert-True ($anim.Code -eq 0) "text-animation graph exit code $($anim.Code)"
    $aj = ($anim.Lines -join "`n") | ConvertFrom-Json -AsHashtable
    Assert-True ($aj.ok -eq $true) 'text-animation graph ok'

    $bad = Invoke-Graph @('-Path','does/not/exist')
    Assert-True ($bad.Code -ne 0) 'missing path rejected'
    Assert-True (($bad.Lines -join ' ') -match 'not found') 'missing path message'

    $tmp = Join-Path ([IO.Path]::GetTempPath()) ('be-pkg-graph-' + [Guid]::NewGuid().ToString('N'))
    try {
        $outFile = Join-Path $tmp 'graph.json'
        $w = Invoke-Graph @('-Path','packages/i18n','-OutFile',$outFile)
        Assert-True ($w.Code -eq 0) 'OutFile write succeeds'
        Assert-True (Test-Path -LiteralPath $outFile -PathType Leaf) 'OutFile exists'
        $saved = Get-Content -LiteralPath $outFile -Raw | ConvertFrom-Json -AsHashtable
        Assert-True ($saved.ok -eq $true) 'OutFile JSON valid'
    } finally {
        if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force }
    }
} finally {
    Pop-Location
}
[ordered]@{ scope = 'package-graph'; checks = $checks; ok = $true } | ConvertTo-Json -Compress
