#requires -Version 7.5
param([Parameter(Mandatory)][string]$Project,
      [Parameter(Mandatory)][ValidatePattern('^(?:Register|[a-z][a-z0-9_]{0,31})$')][string]$Command)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/wang.ps1"
$compiler=Get-Wang
if (![IO.Path]::IsPathFullyQualified($Project) -or $Command -cnotmatch '\A(?:Register|[a-z][a-z0-9_]{0,31})\z') {throw 'Invalid Editor command'}
$root=[IO.Path]::GetFullPath($Project)
$dir=Join-Path $root 'Editor'
$register=$Command -ceq 'Register'
$entry=$register ? 'Toolbar.wang' : "Commands/$Command.wang"
function Physical([string]$Path) {
    $item=Get-Item -Force -LiteralPath $Path
    if ($item.LinkType -or $item.Attributes -band [IO.FileAttributes]::ReparsePoint) {throw "Refusing linked entry: $Path"}
}
for ($p=[IO.DirectoryInfo]$dir; $null -ne $p; $p=$p.Parent) {Physical $p.FullName}
Physical "$root/blackengine.project.json"
Physical "$dir/wang.toml"
if (!$register) {Physical "$dir/Commands"}
Physical "$dir/$entry"
Push-Location -LiteralPath $dir
try {
    if (!$register) {
        & $compiler run $entry
        if ($LASTEXITCODE) {throw "Editor command $Command failed"}
        return
    }
    $lines=@(& $compiler run $entry)
    if ($LASTEXITCODE -or $lines.Count -lt 1 -or $lines.Count -gt 128) {throw 'Expected 1..128 toolbar commands'}
    $ids=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $groups=[Collections.Generic.Dictionary[string,int]]::new([StringComparer]::Ordinal)
    foreach ($line in $lines) {
        $parts=$line.Split([char]9)
        if ($parts.Count -notin 5,6 -or $line -match '[\x00-\x08\x0a-\x1f\x7f]' -or
            $parts[0] -cnotmatch '\A[a-z][a-z0-9_]{0,31}\z' -or
            !$ids.Add($parts[0]) -or $parts[1] -cnotmatch '\A(?:green|blue|gold|neutral)\z' -or
            $parts[3].Trim().Length -eq 0 -or $parts[4].Trim().Length -eq 0 -or
            $parts[3].Length -gt 40 -or $parts[4].Length -gt 40) {throw 'Invalid toolbar command'}
        if ($parts[2] -cmatch '\ADropdown\z') {
            if ($parts.Count -ne 6 -or $parts[5] -cnotmatch '\A(?:top|left|right|play-before|play-after|scene|game|inspector)\z') {
                throw 'Toolbar dropdown requires a top, left, right, play-before, play-after, scene, game or inspector zone'
            }
            $groups.Add($parts[0],0)
            continue
        }
        if ($parts[2] -cnotmatch '\A(?:Scene|Find|Game|Devices|Project|Console|Identity|window:Code|ProjectSettings|Performance|TimeScale:(?:[01](?:\.[0-9]?[1-9])?|2)|node[0-9]{1,9}|Run)\z') {
            throw 'Invalid toolbar command'
        }
        if ($parts.Count -eq 6 -and $parts[5] -cnotmatch '\A(?:top|left|right|play-before|play-after|scene|game|inspector|menu|hidden)\z') {
            if ($parts[5] -cnotmatch '\Agroup:([a-z][a-z0-9_]{0,31})\z') {throw 'Invalid toolbar command'}
            $parent=$Matches[1]
            if (!$groups.ContainsKey($parent)) {throw 'Toolbar child requires a previously declared dropdown'}
            $groups[$parent]++
        }
    }
    if ($groups.ContainsValue(0)) {throw 'Empty toolbar dropdown'}
    $target="$dir/toolbar.beui"
    if (Test-Path -LiteralPath $target) {Physical $target}
    $temp="$dir/.registration-$([Guid]::NewGuid().ToString('N'))"
    try {
        [IO.File]::WriteAllText($temp,"BEUI1"+[char]10+($lines -join [char]10)+[char]10)
        [IO.File]::Move($temp,$target,$true)
    } finally { if (Test-Path -LiteralPath $temp) {Remove-Item -LiteralPath $temp} }
    "Registered $($lines.Count) commands"
} finally {Pop-Location}
