#requires -Version 7.5
# Shared cached native GltfInspect tool builder/runner for PowerShell asset tooling.
. "$PSScriptRoot/wang.ps1"

function Get-GltfInspectTool {
    $engine = Split-Path -Parent $PSScriptRoot
    $binDir = [IO.Path]::Combine($engine, 'build', 'gltf-inspect')
    $bin = [IO.Path]::Combine($binDir, (Get-BeExecutableName 'blackengine'))
    $sources = [Collections.Generic.List[IO.FileInfo]]::new()
    $sources.Add((Get-Item -LiteralPath ([IO.Path]::Combine($engine, 'src', 'tools', 'GltfInspect.wang')) -Force))
    $pkg = [IO.Path]::Combine($engine, 'packages', 'wang-gltf', 'src')
    if (![IO.Directory]::Exists($pkg)) { throw 'Missing vendored wang-gltf package' }
    foreach ($file in [IO.Directory]::EnumerateFiles($pkg, '*.wang', [IO.SearchOption]::AllDirectories)) {
        $sources.Add((Get-Item -LiteralPath $file -Force))
    }
    $needsBuild = ![IO.File]::Exists($bin)
    if (!$needsBuild) {
        $stamp = [IO.File]::GetLastWriteTimeUtc($bin)
        foreach ($source in $sources) {
            if ($source.LastWriteTimeUtc -gt $stamp) { $needsBuild = $true; break }
        }
    }
    if ($needsBuild) {
        $lease = New-BeRunCache
        try {
            $stage = [IO.Path]::Combine($lease.FullName, 'gltf-inspect')
            Push-Location -LiteralPath $engine
            try {
                Invoke-BeProcess (Get-Wang) @(
                    'build-bin', 'src/tools/GltfInspect.wang', '--backend', 'native', '--no-plugins', '-o', $stage
                ) 300 | Out-Null
            } finally { Pop-Location }
            $built = [IO.Path]::Combine($stage, (Get-BeExecutableName 'blackengine'))
            if (![IO.File]::Exists($built)) { throw 'glTF inspector build produced no executable' }
            if ([IO.File]::Exists($binDir)) { $dirItem = Get-Item -LiteralPath $binDir -Force }
            else { $dirItem = Get-Item -LiteralPath ([IO.Directory]::CreateDirectory($binDir).FullName) -Force }
            if (!$dirItem.PSIsContainer -or ($dirItem.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Invalid glTF tool cache' }
            $tmp = $bin + '.tmp-' + [guid]::NewGuid().ToString('N')
            try {
                [IO.File]::Copy($built, $tmp, $true)
                [IO.File]::Move($tmp, $bin, $true)
            } finally {
                if ([IO.File]::Exists($tmp)) { try { [IO.File]::Delete($tmp) } catch { } }
            }
        } finally { Close-BeRunCache $lease }
    }
    return $bin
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