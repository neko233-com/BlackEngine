#requires -Version 7.7
param([Parameter(Mandatory)][string]$Project,
      [Parameter(Mandatory)][ValidatePattern('^[a-z][a-z0-9_]{0,31}$')][string]$Command)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/wang.ps1"
$compiler=Get-Wang
if (![IO.Path]::IsPathFullyQualified($Project) -or $Command -cnotmatch '\A[a-z][a-z0-9_]{0,31}\z') {throw 'Invalid Editor command'}
$root=[IO.Path]::GetFullPath($Project)
$dir=Join-Path $root 'Editor'
$entry="Commands/$Command.wang"
function Physical([string]$Path) {
    $item=Get-Item -Force -LiteralPath $Path
    if ($item.LinkType -or $item.Attributes -band [IO.FileAttributes]::ReparsePoint) {throw "Refusing linked entry: $Path"}
}
for ($p=[IO.DirectoryInfo]$dir; $null -ne $p; $p=$p.Parent) {Physical $p.FullName}
Physical "$root/blackengine.project.json"
Physical "$dir/wang.toml"
Physical "$dir/Commands"
Physical "$dir/$entry"
Push-Location -LiteralPath $dir
try {
    & $compiler run $entry
    if ($LASTEXITCODE) {throw "Editor command $Command failed"}
} finally {Pop-Location}
