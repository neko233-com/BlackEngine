#requires -Version 7.7
# Build genuine local inputs once. The consumer gets an app-only directory
# and can prepare the toolchain later from a separate offline mirror.
[CmdletBinding()]
param()
$ErrorActionPreference='Stop'
. "$PSScriptRoot/wang.ps1"
. "$PSScriptRoot/resolve-gui.ps1"
. "$PSScriptRoot/bootstrap/runtime.ps1"
if (Get-BeInstalledBundle) { throw 'Run this staging test in a source checkout' }
$wang=Get-Wang
$be=Join-Path $PSScriptRoot 'be.ps1'
$engine=Split-Path -Parent $PSScriptRoot
$editor=Join-Path $engine 'editor'
$game=Join-Path $engine 'packages/BlackEngine-Dungeon2D/demo'

function Assert-InstalledRefusal([scriptblock]$Action,[string]$Reason) {
    try { $null=& $Action }
    catch {
        if ($_.Exception.Message -notmatch $Reason) { throw }
        $script:rejections++
        return
    }
    throw "Expected rejection matching $Reason"
}
function Get-InstallInventory([string]$Folder) {
    @(Get-ChildItem -LiteralPath $Folder -Recurse -Force | Sort-Object FullName | ForEach-Object {
        $hash=if ($_.PSIsContainer) { 'dir' } else { Get-BeRuntimeHash $_.FullName }
        "$($_.FullName) $($_.LastWriteTimeUtc.Ticks) $hash"
    }) -join '|'
}

$outer=New-BeRunCache
$old=@($env:PATH,$env:WANG_EXE,$env:WANG_HOME,$env:CC,$env:TARGET_CC,$env:BLACKENGINE_BUNDLE,
    $env:BLACKENGINE_OFFLINE,$env:BLACKENGINE_MIRROR,$env:BLACKENGINE_RUNTIME_ROOT)
try {
    $base=$outer.FullName
    $build=@{Wang=$wang;ExtraArgs=@('--backend','native','--no-plugins');RequireOwnership=$true
        CacheRoot="$base/build-cache";OutDir="$base/bin";TimeoutSeconds=180;SlotWaitSeconds=25}
    Push-Location -LiteralPath $editor
    try { $probe=Invoke-BeBuildBin @build -LockedEditor -Root $editor -Entry 'tests/DesktopRuntimeProbe.wang' }
    finally { Pop-Location }
    Push-Location -LiteralPath $game
    try { $dungeon=Invoke-BeBuildBin @build -LockedGui -Root $engine -Entry 'main.wang' }
    finally { Pop-Location }
    $bundle=Join-Path $base '安装 目录'
    $mirror=[IO.Directory]::CreateDirectory("$base/离线 mirror").FullName
    $private=Join-Path $base '私有 数据'
    $apps=@{dungeon=@{path=$dungeon.Exe.FullName;sha256=$dungeon.Sha256}}
    $stage=& "$PSScriptRoot/bootstrap.ps1" -Action Stage -Root $bundle -Wang $wang -Apps $apps `
        -Probe $probe.Exe.FullName -ProbeSha256 $probe.Sha256 | ConvertFrom-Json
    $lock=Get-Content -LiteralPath $stage.manifest -Raw | ConvertFrom-Json
    foreach ($asset in $lock.wang,$lock.gui) {
        [IO.File]::Move((Join-Path $bundle $asset.file),(Join-Path $mirror $asset.file))
    }
    # A second disposable fixture carries the same trusted manifest and
    # deliberately damaged, same-length executables. Never execute these.
    $damaged=Join-Path $base 'damaged'
    $null=[IO.Directory]::CreateDirectory("$damaged/bin")
    [IO.File]::Copy($stage.manifest,"$damaged/runtime.json")
    foreach ($app in $lock.apps.probe,$lock.apps.dungeon) {
        $bytes=[IO.File]::ReadAllBytes((Join-Path $bundle 'bin' $app.file))
        $bytes[$bytes.Length-1]=$bytes[$bytes.Length-1] -bxor 1
        [IO.File]::WriteAllBytes((Join-Path $damaged 'bin' $app.file),$bytes)
    }
    $original=Get-InstallInventory $bundle
    $badBefore=Get-InstallInventory $damaged
    $env:PATH=[IO.Directory]::CreateDirectory("$base/empty").FullName
    $env:WANG_EXE=$null
    $env:WANG_HOME=$null
    $env:CC=$null
    $env:TARGET_CC=$null
    $env:BLACKENGINE_MIRROR=$null
    $env:BLACKENGINE_BUNDLE=$bundle
    $env:BLACKENGINE_RUNTIME_ROOT=$private
    $env:BLACKENGINE_OFFLINE='1'
    $rejections=0
    Push-Location -LiteralPath $env:PATH
    try {
        if (Get-Command git,cc,wang -CommandType Application -ErrorAction SilentlyContinue) { throw 'Expected an empty consumer PATH' }
        Assert-InstalledRefusal { & $be setup --verify } 'Bootstrap unavailable'
        if ([IO.Path]::Exists($private)) { throw 'Verification unexpectedly provisioned private storage' }
        $env:BLACKENGINE_BUNDLE=$damaged
        try {
            Assert-InstalledRefusal { & $be doctor } 'Installed application missing or hash'
            Assert-InstalledRefusal { & $be demo dungeon check } 'Installed application missing or hash'
        } finally { $env:BLACKENGINE_BUNDLE=$bundle }
        if ((Get-InstallInventory $damaged) -cne $badBefore) { throw 'Damaged installation was rewritten' }
        $diagnostic=& $be doctor | ConvertFrom-Json
        $demo=& $be demo dungeon check | ConvertFrom-Json
        if ($diagnostic.origin -cne 'Installed' -or $diagnostic.format -cne 'be.desktop-runtime/1' -or
            $diagnostic.context -cne 'untested' -or $diagnostic.code -in 'compiler','gui-cache','binary','runtime') {
            throw "Expected a prebuilt windowless desktop report: $diagnostic"
        }
        if (!$demo.ok -or !$demo.headless -or !$demo.prebuilt -or $demo.bypass -cne 'prebuilt' -or $demo.compileMs -ne 0 -or
            $demo.sha256 -ne $dungeon.Sha256 -or $demo.report.Count -ne 1 -or
            $demo.report[0] -cne 'survey floor=2 digest=165432782 steps=24 cell=894 hasKey=false saved=true') {
            throw "Expected the original prebuilt dungeon replay: $demo"
        }
        if ($env:WANG_HOME -or $env:WANG_EXE -or (Get-ChildItem -LiteralPath $private -Force | Where-Object Name -ne '.wang-tmp')) {
            throw 'Prebuilt commands unexpectedly prepared or compiled a toolchain'
        }
        Assert-InstalledRefusal { & $be setup --offline } 'unavailable offline'
        $ready=& $be setup --offline --mirror $mirror | ConvertFrom-Json
        $verified=& $be setup --verify | ConvertFrom-Json
        if (!$ready.ok -or $ready.cacheHit -or $ready.source -cne 'mirror' -or !$verified.ok -or !$verified.cacheHit -or
            $ready.runtime -cne $verified.runtime -or (Get-BeRuntimeHash $verified.wangExe) -cne $lock.wang.sha256 -or
            (Get-BeGuiTreeHash $verified.guiRoot) -cne $lock.gui.tree) { throw 'Offline setup or verify failed' }
        if ((Get-InstallInventory $bundle) -cne $original) {throw 'Installed directory changed'}
        [ordered]@{ok=$true;backend=$diagnostic.backend;prebuilt=$demo.prebuilt;report=$demo.report[0]
            source=$ready.source;verified=$verified.cacheHit;readOnly=$true;rejected=$rejections} | ConvertTo-Json -Compress
    } finally { Pop-Location }
} finally {
    $env:PATH,$env:WANG_EXE,$env:WANG_HOME,$env:CC,$env:TARGET_CC,$env:BLACKENGINE_BUNDLE,
        $env:BLACKENGINE_OFFLINE,$env:BLACKENGINE_MIRROR,$env:BLACKENGINE_RUNTIME_ROOT=$old
    Close-BeRunCache $outer
}
