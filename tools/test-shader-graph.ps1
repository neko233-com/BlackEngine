#requires -Version 7.5
# ShaderGraph focused gate: strict ownership, embedded JSON dependency graph,
# VM/native parity, and one emitted WGSL sample. Real GPU compilation stays a
# separate acceptance pass; this script never opens a window or browser.
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
Push-Location $root
try {
    . ./scripts/guard.ps1
    $w = Get-Wang
    $pkg = Join-Path $root "packages/BlackEngine-ShaderGraph"
    Push-Location $pkg
    try {
        Invoke-BeProcess $w @("check", "src/ShaderGraph.wang", "--ownership") 60 -SlotWaitSeconds 30 | Out-Null
        Invoke-BeProcess $w @("check", "src/Preview.wang", "--ownership") 60 -SlotWaitSeconds 30 | Out-Null
        Invoke-BeProcess $w @("check", "src/EditorDocument.wang", "--ownership") 60 -SlotWaitSeconds 30 | Out-Null
        Invoke-BeProcess $w @("check", "src/PbrGraph.wang", "--ownership") 60 -SlotWaitSeconds 30 | Out-Null
        Invoke-BeProcess $w @("check", "src/GuiEditor.wang", "--ownership") 60 -SlotWaitSeconds 30 | Out-Null
        $graphText = @(Invoke-BeProcess $w @("package-graph", "src/ShaderGraph.wang", "--json") 45 -SlotWaitSeconds 30) -join "`n"
        $graph = $graphText | ConvertFrom-Json -Depth 32
        if (@($graph.diagnostics).Count -ne 0) { throw "ShaderGraph package-graph reported diagnostics" }
        $vm = @(Invoke-BeProcess $w @("test", "tests/ShaderGraph.test.wang", "-j", "1") 90 -SlotWaitSeconds 30) -join "`n"
        $vm += "`n" + (@(Invoke-BeProcess $w @("test", "tests/ShaderGraphEditor.test.wang", "-j", "1") 90 -SlotWaitSeconds 30) -join "`n")
        $vm += "`n" + (@(Invoke-BeProcess $w @("test", "tests/PbrGraph.test.wang", "-j", "1") 90 -SlotWaitSeconds 30) -join "`n")
        $vm += "`n" + (@(Invoke-BeProcess $w @("test", "tests/GuiEditor.test.wang", "-j", "1") 90 -SlotWaitSeconds 30) -join "`n")
        $native = @(Invoke-BeProcess $w @("test", "tests/ShaderGraph.test.wang", "-j", "1", "--native") 150 -SlotWaitSeconds 30) -join "`n"
        $native += "`n" + (@(Invoke-BeProcess $w @("test", "tests/ShaderGraphEditor.test.wang", "-j", "1", "--native") 150 -SlotWaitSeconds 30) -join "`n")
        $native += "`n" + (@(Invoke-BeProcess $w @("test", "tests/PbrGraph.test.wang", "-j", "1", "--native") 150 -SlotWaitSeconds 30) -join "`n")
        $native += "`n" + (@(Invoke-BeProcess $w @("test", "tests/GuiEditor.test.wang", "-j", "1", "--native") 150 -SlotWaitSeconds 30) -join "`n")
        $vmCount = 0; $nativeCount = 0
        $vmMatches = [regex]::Matches($vm, 'result: (\d+) passed, 0 skipped, 0 failed, (\d+) total')
        if ($vmMatches.Count -ne 4) { throw "ShaderGraph VM suite incomplete: $vm" }
        $vmCount = 0
        foreach ($m in $vmMatches) {
            if ([int]$m.Groups[1].Value -ne [int]$m.Groups[2].Value) { throw "ShaderGraph VM suite incomplete: $vm" }
            $vmCount += [int]$m.Groups[1].Value
        }
        $nativeMatches = [regex]::Matches($native, 'native: (\d+) passed, 0 failed, 0 unsupported')
        if ($nativeMatches.Count -ne 4) { throw "ShaderGraph native suite incomplete: $native" }
        $nativeCount = 0
        foreach ($m in $nativeMatches) { $nativeCount += [int]$m.Groups[1].Value }
        if ($vmCount -ne 14 -or $nativeCount -ne 14) { throw "expected 14 VM and 14 native tests, got $vmCount/$nativeCount" }
        $wgsl = @(Invoke-BeProcess $w @("run", "cli/Main.wang", "--", "examples/Rim.shadergraph.json", "wgsl") 60 -SlotWaitSeconds 30) -join "`n"
        if ($wgsl -notmatch "@fragment" -or $wgsl -notmatch "textureSample\(") { throw "ShaderGraph CLI did not emit WGSL" }
        $pbrWgsl = @(Invoke-BeProcess $w @("run", "cli/Pbr.wang", "--", "example", "wgsl") 60 -SlotWaitSeconds 30) -join "`n"
        if ($pbrWgsl -notmatch "@vertex" -or $pbrWgsl -notmatch "@fragment" -or
            $pbrWgsl -notmatch "@location\(3\) emissive" -or $pbrWgsl -notmatch "textureSampleLevel\(") {
            throw "PbrGraph CLI did not emit vertex + 4-target G-buffer WGSL"
        }
        [ordered]@{ ok = $true; interpreter = $vmCount; native = $nativeCount; modules = @($graph.graph.modules).Count; wgslBytes = $wgsl.Length; pbrWgslBytes = $pbrWgsl.Length } | ConvertTo-Json -Compress
    } finally { Pop-Location }
} finally {
    Pop-Location
}
