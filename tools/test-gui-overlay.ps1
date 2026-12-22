#requires -Version 7.7
# Stage the trusted local bundle once, then remove Git from the consumer PATH.
[CmdletBinding()]
param([switch]$InspectOnly)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/wang.ps1"
. "$PSScriptRoot/resolve-gui.ps1"
. "$PSScriptRoot/bootstrap/runtime.ps1"
. "$PSScriptRoot/bootstrap/overlay.ps1"
$engine=[IO.Path]::GetFullPath("$PSScriptRoot/..")
$demo=Join-Path $engine 'packages/BlackEngine-Dungeon2D/demo'
$editor=Join-Path $engine 'editor'
$wang=Get-Wang
$linker=if ($env:CC) { $env:CC } else { 'cc' }
$cc=Get-Command $linker -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
function Assert-OverlayRejected([scriptblock]$Action,[string]$Reason) {
    try { $null=& $Action }
    catch { if ($_.Exception.Message -match $Reason) { return };throw }
    throw "Expected rejection matching $Reason"
}
function Assert-OfflineIndex([string]$Key,[string]$Gui) {
    $guiHash=Get-BeRuntimeHash "$Gui/src/gui.wang"
    foreach ($file in Get-ChildItem -LiteralPath "$env:BLACKENGINE_RUNTIME_ROOT/build-cache" -Recurse -File -Filter '*.idx') {
        $lines=[IO.File]::ReadAllLines($file.FullName)
        if ($lines.Count -lt 4 -or $lines[2] -cne $Key) {continue}
        if ($lines -notcontains "@gui/src/gui.wang`t$guiHash" -or $lines -match 'run-[0-9a-f]{32}|^(?:[\\/]|[a-z]:)') {
            throw 'Build index included a temporary path or lost its pinned GUI source'
        }
        return
    }
    throw 'Missing installed build index'
}
$before=@($env:PATH,$env:WANG_HOME,$env:WANG_EXE,$env:CC,$env:BLACKENGINE_RUNTIME_ROOT,$env:BLACKENGINE_BUNDLE,$env:BLACKENGINE_OFFLINE)
$outer=New-BeRunCache
try {
    $base=$outer.FullName
    $bundle=Join-Path $base 'offline GUI'
    $null=& "$PSScriptRoot/bootstrap.ps1" -Action Stage -Root $bundle -Wang $wang
    $env:BLACKENGINE_BUNDLE=$bundle
    $env:BLACKENGINE_RUNTIME_ROOT=Join-Path $base '运行时'
    $env:BLACKENGINE_OFFLINE='1'
    $env:PATH=[IO.Directory]::CreateDirectory("$base/empty").FullName
    $env:WANG_HOME=$null
    $env:WANG_EXE=$null
    $env:CC=if ($cc) { $cc.Source } else { $null }
    $runtime=& "$PSScriptRoot/bootstrap.ps1" -Action Prepare -Bundle $bundle -Root $env:BLACKENGINE_RUNTIME_ROOT -Offline | ConvertFrom-Json
    $compiler=Get-Wang
    if ($compiler -cne $runtime.wangExe -or $env:WANG_HOME -cne $runtime.wangHome) {throw 'Unexpected installed compiler or runtime home'}
    if (Get-Command git -CommandType Application -ErrorAction SilentlyContinue) { throw 'Unexpected Git on offline PATH' }
    $rows=[Collections.Generic.List[object]]::new()
    foreach ($case in @(
        @{Project=$editor;Root=$editor;Entry="$editor/tests/DesktopRuntimeProbe.wang";Mode='--status'},
        @{Project=$demo;Root=$engine;Entry="$demo/main.wang";Mode='--smoke'}
    )) {
        $binding=@{Project=$case.Project;Root=$case.Root;Entry=$case.Entry;Gui=$runtime.guiRoot;Bundle=$bundle}
        $manifest=Get-BeRuntimeHash "$($case.Project)/wang.toml"
        $lock=Get-BeRuntimeHash "$($case.Project)/wang.lock"
        $bad=$binding.Clone()
        $bad.Entry=Join-Path $engine 'src/main.wang'
        Assert-OverlayRejected { New-BeGuiOverlay @bad } 'source boundary'
        $bad=$binding.Clone()
        $bad.Gui="$($runtime.guiRoot)/src"
        Assert-OverlayRejected { New-BeGuiOverlay @bad } 'verified bundled GUI'
        $overlay=New-BeGuiOverlay @binding
        try {
            $leased=$overlay.Run.FullName
            if ($overlay.Count -gt 100 -or !([IO.File]::ReadAllText("$($overlay.Project)/wang.toml")).Contains('gui = { path = "../gui" }')) {
                throw 'Expected a bounded entry closure with a verified path binding'
            }
            if ($InspectOnly) {
                Push-Location -LiteralPath $overlay.Project
                try {
                    $null=Invoke-BeProcess $compiler @('check',$overlay.Entry,'--ownership') 60 -SlotWaitSeconds 25
                } finally { Pop-Location }
            }
            Assert-BeGuiOverlay $overlay
            $extra="$($overlay.Entry).extra.wang"
            [IO.File]::WriteAllText($extra,'// untracked')
            Assert-OverlayRejected { Assert-BeGuiOverlay $overlay } 'Unexpected GUI overlay file'
            [IO.File]::Delete($extra)
            [IO.File]::AppendAllText($overlay.Entry,"// edited private copy")
            Assert-OverlayRejected { Assert-BeGuiOverlay $overlay } 'changed'
        } finally { Close-BeGuiOverlay $overlay }
        if ([IO.Directory]::Exists($leased)) { throw 'Unreleased overlay' }
        $row=[ordered]@{mode=$case.Mode;inputs=$overlay.Count;tamperRejected=$true}
        if (!$InspectOnly) {
            $build=@{Wang=$compiler;Root=$case.Root;Entry=$case.Entry;OutDir="$base/bin"
                RequireOwnership=$true;ExtraArgs=@('--backend','native','--no-plugins');TimeoutSeconds=120;SlotWaitSeconds=25}
            if ($case.Project -ceq $editor) { $build.LockedEditor=$true } else { $build.LockedGui=$true }
            Push-Location -LiteralPath $case.Project
            try {
                $cold=Invoke-BeBuildBin @build
                $warm=Invoke-BeBuildBin @build
            } finally { Pop-Location }
            if ($cold.Cached -or !$warm.Cached -or $warm.CompileMs -ne 0 -or $cold.Sha256 -cne $warm.Sha256 -or $cold.Key -cne $warm.Key) { throw 'Expected cold build then verified cache hit' }
            Assert-OfflineIndex $warm.Key $runtime.guiRoot
            Push-Location -LiteralPath $base
            try { $output=Invoke-BeProcess $warm.Exe.FullName @($case.Mode) 30 -SlotWaitSeconds 25 }
            finally { Pop-Location }
            if ($case.Mode -eq '--status') {
                $status=$output | ConvertFrom-Json
                if ($status.format -cne 'be.desktop-runtime/1' -or $status.context -cne 'untested') { throw 'Unexpected desktop diagnostic' }
                $row.output=$status.backend
            } else {
                if ($output -notmatch '^survey floor=2 digest=165432782 steps=24 cell=894 hasKey=false saved=true$') {
                    throw "Unexpected demo replay: $output"
                }
                $row.output=$output
            }
            $row.cached=$warm.Cached
            $row.coldMs=$cold.ElapsedMs
            $row.warmMs=$warm.ElapsedMs
        }
        if ($manifest -cne (Get-BeRuntimeHash "$($case.Project)/wang.toml") -or $lock -cne (Get-BeRuntimeHash "$($case.Project)/wang.lock")) {
            throw 'Modified original manifest or lock'
        }
        $rows.Add($row)
    }
    [ordered]@{ok=$true;git=$false;cases=$rows} | ConvertTo-Json -Compress -Depth 4
} finally {
    $env:PATH,$env:WANG_HOME,$env:WANG_EXE,$env:CC,$env:BLACKENGINE_RUNTIME_ROOT,$env:BLACKENGINE_BUNDLE,$env:BLACKENGINE_OFFLINE=$before
    Close-BeRunCache $outer
}
