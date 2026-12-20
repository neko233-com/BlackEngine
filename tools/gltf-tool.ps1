#requires -Version 7.5
# Shared cached native GltfInspect tool builder/runner for PowerShell asset tooling.
. "$PSScriptRoot/wang.ps1"

function Get-GltfInspectTool {
    $engine = Split-Path -Parent $PSScriptRoot
    $binDir = [IO.Path]::Combine($engine, 'build', 'gltf-inspect')
    $built = Invoke-BeBuildBin -Wang (Get-Wang) -Entry (Join-Path $engine 'src/tools/GltfInspect.wang') -OutDir $binDir `
        -ExtraArgs @('--backend', 'native', '--no-plugins') -TimeoutSeconds 300 -Root $engine
    return $built.Exe.FullName
}

function Invoke-GltfInspect([string]$Path) {
    $tool = Get-GltfInspectTool
    $lines = Invoke-BeProcess $tool @($Path) 60
    $jsonLine = (@($lines) -join "`n")
    $match = [regex]::Match($jsonLine, '(?m)^\{"format":"blackengine\.gltf-inspect/1".*\}\s*$')
    if (!$match.Success) { throw "Unexpected glTF inspector output: $jsonLine" }
    $summary = $match.Value.Trim() | ConvertFrom-Json -DateKind String
    if (!$summary.ok) { throw 'glTF inspector rejected the asset' }
    return $summary
}