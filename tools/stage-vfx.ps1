#requires -Version 7.7
# A fresh engine stage may already contain src/particles/PlayerEmitter.wang.
# Reference runners start empty. Both use the same relative import graph.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Stage)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/player-boundary.ps1"
$engine=Split-Path -Parent $PSScriptRoot
$destination=Get-Item -LiteralPath $Stage -Force
if (!$destination.PSIsContainer -or $destination.LinkType -or
    ($destination.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $destination.FullName -eq $engine) {
    throw 'Expected a private particle staging directory'
}
foreach ($relative in 'packages/vfx/src/Vfx.wang','src/particles/PlayerEmitter.wang') {
    $parts=$relative.Split('/')
    $source=$engine
    $target=$destination.FullName
    for ($i=0;$i -lt $parts.Count-1;$i++) {
        $source=Join-Path $source $parts[$i]
        $target=Join-Path $target $parts[$i]
        if (![IO.Path]::Exists($target)) { [void][IO.Directory]::CreateDirectory($target) }
        foreach ($directory in $source,$target) {
            $item=Get-Item -LiteralPath $directory -Force
            if (!$item.PSIsContainer -or $item.LinkType -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                throw "Invalid particle staging directory: $directory"
            }
        }
    }
    $source=Join-Path $source $parts[-1]
    $target=Join-Path $target $parts[-1]
    foreach ($file in $source,$target) {
        if ($file -eq $target -and ![IO.Path]::Exists($file)) { continue }
        $item=Get-Item -LiteralPath $file -Force
        if ($item.PSIsContainer -or $item.LinkType -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
            (!$IsWindows -and $item.UnixStat.ItemType -ne 'File')) { throw "Invalid particle source: $relative" }
        Assert-BePlayerInput $file
    }
    if ([IO.Path]::Exists($target)) {
        if ((Get-FileHash -LiteralPath $source).Hash -cne (Get-FileHash -LiteralPath $target).Hash) {
            throw "Conflicting staged particle source: $relative"
        }
    } else { [IO.File]::Copy($source,$target) }
}
