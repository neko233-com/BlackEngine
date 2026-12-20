#requires -Version 7.7
param([string]$Wang=$env:WANG_EXE)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$root = [IO.Path]::GetFullPath("$PSScriptRoot/..")
$out = [IO.Directory]::CreateDirectory("$root/build/inspector-rules-$([guid]::NewGuid().ToString('N'))").FullName
$project = [IO.Directory]::CreateDirectory("$out/检查器 QA").FullName
$path = "$project/Editor/inspector.beui"
function Probe([string]$Mode, [string]$Folder = $project) {
    $si = [Diagnostics.ProcessStartInfo]::new("$out/bin/BlackEngine-Editor.exe")
    $si.UseShellExecute = $false
    $si.CreateNoWindow = $true
    $si.ArgumentList.Add($Folder)
    $si.ArgumentList.Add($Mode)
    $child = [Diagnostics.Process]::Start($si)
    try {
        if (!$child.WaitForExit(10000) -or $child.ExitCode) {throw "Unexpected $Mode result in $Folder"}
    } finally { $child.Dispose() }
}
Push-Location $root
try {
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/InspectorRulesStorage.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    Probe missing
    [void][IO.Directory]::CreateDirectory("$project/Editor")
    Probe missing
    $guide = Get-Content -LiteralPath "$root/docs/inspector-rules.md" -Raw
    $example = [regex]::Match($guide,'(?s)```text\r?\n(.*?)```').Groups[1].Value
    if (!$example.StartsWith('BEINSPECTOR1')) {throw 'Missing copyable example'}
    [IO.File]::WriteAllText($path,$example)
    $hash = (Get-FileHash -LiteralPath $path).Hash
    Probe valid
    if ((Get-FileHash -LiteralPath $path).Hash -ne $hash) {throw 'Project write detected'}
    Probe invalid "$project/Editor/.."
    $linked = [IO.Directory]::CreateDirectory("$out/linked").FullName
    [void](New-Item -ItemType Junction -Path "$linked/Editor" -Target "$project/Editor")
    Probe invalid $linked
    [IO.File]::WriteAllText($path,'x'*4001)
    Probe invalid
    [IO.File]::WriteAllBytes($path,[byte[]](0xFF,0xFE))
    Probe invalid
    [IO.File]::WriteAllText($path,$example)
    [void](New-Item -ItemType HardLink -Path "$out/alias.beui" -Target $path)
    Probe invalid
    "PASS Inspector declaration: absent folder/file, guide, traversal, junction, limit, UTF-8 and link count. $out"
} finally {Pop-Location}
