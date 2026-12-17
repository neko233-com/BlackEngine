#requires -Version 7.5
# Dedicated build tree and Android identity, never the project's installed package.
param([Parameter(Mandatory)][string]$OutDir)
$ErrorActionPreference='Stop'
$root=(Get-Item -LiteralPath "$PSScriptRoot/../../..").FullName
$directory=[IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetFullPath($OutDir))
$relative=[IO.Path]::GetRelativePath($root,$directory).Replace('\','/')
if ($relative -cnotmatch '\Abuild/android-preview/([a-f0-9]{32})\z') {
    throw 'Expected build/android-preview/<32 lowercase hex digits> for comparison'
}
$id=$Matches[1]
$package='com.neko233.codepreview.p'+$id.Substring(0,16)+'.b'+$id.Substring(16)
$current=$root
foreach ($part in $relative.Split('/')) {
    $current=Join-Path $current $part
    if ([IO.Path]::Exists($current) -and
        (![IO.Directory]::Exists($current) -or ([IO.File]::GetAttributes($current) -band [IO.FileAttributes]::ReparsePoint))) {
        throw 'Unexpected file or link in comparison output path'
    }
}
if ([IO.Path]::Exists($directory)) { throw 'Choose a new Android comparison output directory' }
$package
