#requires -Version 7.7
# Filesystem host for the Wang library planner. No Git or publisher access.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Source,
    [Parameter(Mandatory)][string]$Out,
    [string[]]$Resource = @(),
    [string]$WangExe
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
$engine=[IO.Path]::GetFullPath("$PSScriptRoot/..")
$wang=Get-Wang -WangExe $WangExe
$sourceRoot=[IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetFullPath($Source,$PWD.Path))
$target=[IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetFullPath($Out,$PWD.Path))
$parent=[IO.Path]::GetDirectoryName($target)
if (!$parent -or [IO.Path]::Exists($target) -or $target.StartsWith($sourceRoot+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)) {
    throw 'Choose an absent output outside the source package'
}
foreach ($dir in $sourceRoot,$parent) {
    if (![IO.Directory]::Exists($dir) -or ([IO.File]::GetAttributes($dir) -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Expected an existing, unlinked directory: $dir"
    }
}

function Get-LibraryFile([string]$Relative) {
    $path=$sourceRoot
    foreach ($part in $Relative.Split('/')) {
        $path=Join-Path $path $part
        $item=Get-Item -LiteralPath $path -Force
        if ($item.Name -cne $part -or $item.LinkType -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Refusing linked or case-mismatched library input: $Relative"
        }
    }
    $limit=if ($Relative -ceq 'wang.toml') { 64KB } elseif ($Relative.EndsWith('.wang')) { 4MB } else { 16MB }
    if ($item.PSIsContainer -or $item.Length -lt 1 -or $item.Length -gt $limit) { throw "Invalid library input: $Relative" }
    return $item
}

$null=Get-LibraryFile 'wang.toml'
if ([IO.Path]::Exists("$sourceRoot/wang.lock")) { throw 'Standalone export does not support a package lock or external dependencies' }
$extras=@($Resource)
foreach ($name in 'LICENSE','LICENSE.md','LICENSE.txt','NOTICE','NOTICE.md','NOTICE.txt') {
    if ([IO.Path]::Exists("$sourceRoot/$name") -and $extras -cnotcontains $name) { $extras+=$name }
}
$lease=New-BeRunCache
$ownStage=$false
try {
    $root=$lease.FullName
    $graph="$root/portable.json"
    $null=& "$PSScriptRoot/package-graph.ps1" -Path $sourceRoot -Portable -OutFile $graph -WangExe $wang
    $built=Invoke-BeBuildBin -Wang $wang -Entry "$engine/src/tools/LibraryExportCli.wang" -Root $engine -OutDir "$root/inspect" -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 150 -SlotWaitSeconds 30 -RequireOwnership
    $tool=$built.Exe.FullName
    $raw=Invoke-BeProcess $tool (@($graph,$sourceRoot,'plan')+$extras) 45 -SlotWaitSeconds 30
    $plan=$raw | ConvertFrom-Json -DateKind String
    if (!$plan.ok) { throw $plan.error }

    $stage=Join-Path $parent ('.be-library-'+[guid]::NewGuid().ToString('N'))
    $null=New-Item -Path $stage -ItemType Directory
    $ownStage=$true
    $bytes=0L
    foreach ($file in $plan.files) {
        $item=Get-LibraryFile $file
        $bytes+=$item.Length
        if ($bytes -gt 64MB) { throw 'Library export exceeds 64 MiB' }
        $dst=Join-Path $stage $file
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dst))
        [IO.File]::Copy($item.FullName,$dst)
    }
    $stagedGraph="$root/staged.json"
    $null=& "$PSScriptRoot/package-graph.ps1" -Path $stage -Portable -OutFile $stagedGraph -WangExe $wang
    if ([IO.File]::ReadAllText($stagedGraph) -cne [IO.File]::ReadAllText($graph)) { throw 'Staged library graph differs from source' }
    $verified=Invoke-BeProcess $tool (@($stagedGraph,$stage,'check')+$extras) 45 -SlotWaitSeconds 30
    $result=$verified | ConvertFrom-Json -DateKind String
    if (!$result.ok) { throw $result.error }
    if ($verified -cne $raw) { throw 'Staged export inventory differs from plan' }
    [IO.Directory]::Move($stage,$target)
    $ownStage=$false
    $verified
} finally {
    if ($ownStage) { [IO.Directory]::Delete($stage,$true) }
    Close-BeRunCache $lease
}
