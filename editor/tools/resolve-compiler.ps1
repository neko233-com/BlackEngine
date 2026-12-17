#requires -Version 7.7
. "$PSScriptRoot/../../scripts/guard.ps1"

# Resolve paths before moving into an editor fixture or isolated profile.
function Resolve-EditorCompiler([string]$Wang = $env:WANG_EXE) {
    if (!$Wang) { return Get-Wang }
    if (!(Test-Path -LiteralPath $Wang -PathType Leaf)) { throw "Invalid Wang compiler path: $Wang" }
    return (Get-Item -LiteralPath $Wang).FullName
}
