#requires -Version 7.7
# Filesystem integration only. Wang owns the graph, edit, and replay tests.
[CmdletBinding()]
param()
$ErrorActionPreference='Stop'
. "$PSScriptRoot/wang.ps1"

function Invoke-VfxFixture([string[]]$Flags,[string]$Path=$asset) {
    & "$PSScriptRoot/be.ps1" asset vfx $project $Path @Flags | ConvertFrom-Json -DateKind String
}
function Assert-VfxRejected([string]$Expected,[string[]]$Flags,[string]$Path=$asset) {
    try { $null=Invoke-VfxFixture $Flags $Path }
    catch {
        if ($_.Exception.Message -notmatch $Expected) { throw }
        $script:rejected++
        return
    }
    throw "Expected VFX rejection matching $Expected"
}
function Get-VfxDigest {
    @(Get-ChildItem -LiteralPath $project -Force -Recurse -File | Sort-Object FullName | ForEach-Object {
        "$($_.FullName) $((Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash)"
    }) -join '|'
}

$run=New-BeRunCache
try {
    $rejected=0
    $project=Join-Path $run.FullName '火花 Demo'
    $asset='assets/测试 样例/'+((('v'*90)+'/')*3)+'Hit.vfxgraph.json'
    $file=Join-Path $project $asset
    $null=[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($file))
    $fixture=Join-Path $PSScriptRoot '../packages/BlackEngine-VFXGraph/tests/Asset.test.wang'
    $raw=(Invoke-BeProcess (Get-Wang) @('run',$fixture) 40 -SlotWaitSeconds 25) -join [char]10
    [IO.File]::WriteAllText("$project/blackengine.project.json",'{"format":"blackengine.project/1"}')
    [IO.File]::WriteAllText("$project/assets/keep.txt",'unchanged')
    [IO.File]::WriteAllText($file,$raw)
    $initial=Get-VfxDigest
    Assert-VfxRejected 'Missing asset metadata' @()
    if ((Get-VfxDigest) -cne $initial) { throw 'Inspection wrote metadata' }
    # Only the disposable test project opts into GUID initialization.
    $null=& "$PSScriptRoot/asset-guid.ps1" -Project $project -Action ensure
    $before=Get-VfxDigest
    $edit=@('--event','Hit','--ticks','12','--set','2','count','20')
    $preview=Invoke-VfxFixture $edit
    $sha=$preview.sha256
    if ($preview.mode -cne 'preview' -or $preview.before.particles -ne 42 -or $preview.before.hash -ne 1153008816 -or
        $preview.after.particles -ne 20 -or $preview.after.hash -ne 1611843401 -or $preview.seed -ne 739 -or
        $preview.after.values -ne 140 -or $sha -ne (Get-FileHash -LiteralPath $file).Hash) { throw 'Incorrect VFX preview' }
    $commit=$edit+@('--apply','--expect',$sha)
    Assert-VfxRejected 'apply requires' ($edit+@('--apply'))
    Assert-VfxRejected 'VFX graph:' @('--set','2','count','0','--apply','--expect',$sha)
    Assert-VfxRejected 'VFX graph:' @('--set','2','next','1','--apply','--expect',$sha)
    Assert-VfxRejected 'Unsafe path' $commit 'assets/../outside.vfxgraph.json'
    Assert-VfxRejected 'Asset not found' $commit $asset.Replace('Hit','hit')
    Assert-VfxRejected 'Expected assets/' $commit 'assets/keep.txt'
    if ((Get-VfxDigest) -cne $before) { throw 'VFX preview or invalid edit changed project contents' }
    $links='untested'
    if (!$IsWindows) {
        $alias=Join-Path $run.FullName 'external.vfxgraph.json'
        [IO.File]::Move($file,$alias)
        try {
            $null=[IO.File]::CreateSymbolicLink($file,$alias)
            try { Assert-VfxRejected 'Linked asset' $commit }
            finally { [IO.File]::Delete($file) }
            $null=New-Item -ItemType HardLink -Path $file -Target $alias
            try { Assert-VfxRejected 'Linked, empty' $commit }
            finally { [IO.File]::Delete($file) }
        } finally { [IO.File]::Move($alias,$file) }
        $links='rejected'
    }
    if ((Get-VfxDigest) -cne $before) { throw 'Changed linked inputs' }
    [IO.File]::WriteAllText($file,'broken')
    $broken=Get-VfxDigest
    Assert-VfxRejected 'VFX graph:' @()
    if ((Get-VfxDigest) -cne $broken) { throw 'Changed malformed input' }
    [IO.File]::WriteAllText($file,$raw)
    $written=Invoke-VfxFixture $commit
    if ($written.mode -cne 'apply' -or $written.guid -cne $preview.guid -or $written.payload -or
        $written.candidateSha256 -cne $preview.candidateSha256) { throw 'VFX commit differs from preview' }
    $after=Get-VfxDigest
    Assert-VfxRejected 'SHA256 conflict' $commit
    $current=Invoke-VfxFixture @()
    if ($current.mode -cne 'inspect' -or $current.guid -cne $preview.guid -or $current.sha256 -cne $preview.candidateSha256 -or
        $current.after.particles -ne 20 -or $current.after.hash -ne $preview.after.hash -or
        $current.event -cne $preview.event -or $current.ticks -ne $preview.ticks -or $current.seed -ne $preview.seed -or
        $after -cne $before.Replace($sha.ToUpperInvariant(),$current.sha256.ToUpperInvariant()) -or (Get-VfxDigest) -cne $after) {
        throw 'Unexpected VFX asset or unrelated project change'
    }
    [ordered]@{ok=$true;guidStable=$true;before=$preview.before;after=$current.after;rejected=$rejected;links=$links} | ConvertTo-Json -Depth 3 -Compress
} finally { Close-BeRunCache $run }
