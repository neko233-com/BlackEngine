#requires -Version 7.7
# Source builds use the editor's verified GUI binding. A trusted installer can
# instead supply its own build and digest without invoking Wang or Git.
[CmdletBinding(DefaultParameterSetName='Source')]
param(
    [switch]$Context,
    [Parameter(Mandatory,ParameterSetName='Installed')][string]$Probe,
    [Parameter(Mandatory,ParameterSetName='Installed')][string]$Sha256
)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/wang.ps1"
$mode=if ($Context) { '--context' } else { '--status' }
$origin=$PSCmdlet.ParameterSetName
$stage='binary'
try {
    if ($origin -eq 'Installed') {
        $file=Get-Item -LiteralPath $Probe -Force
        if ($file.PSIsContainer -or $file.LinkType -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
            $Sha256 -notmatch '\A[0-9a-f]{64}\z' -or (Get-FileHash -LiteralPath $file.FullName).Hash -ne $Sha256) {
            throw 'Unverified desktop probe'
        }
        $exe=$file.FullName
    } else {
        . "$PSScriptRoot/resolve-gui.ps1"
        $stage='compiler'
        $wang=Get-Wang
        $editor=[IO.Path]::GetFullPath("$PSScriptRoot/../editor")
        $stage='gui-cache'
        $binding=Read-BeGuiPin ([IO.File]::ReadAllText("$editor/wang.toml")) ([IO.File]::ReadAllText("$editor/wang.lock"))
        $null=Get-BeGuiRoot $editor
        $stage='build'
        Push-Location -LiteralPath $editor
        try {
            $built=Invoke-BeBuildBin -Wang $wang -Entry "$editor/tests/DesktopRuntimeProbe.wang" -Root $editor `
                -OutDir "$editor/build/desktop-runtime" -LockedEditor -RequireOwnership `
                -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 120 -SlotWaitSeconds 25
        } finally { Pop-Location }
        $exe=$built.Exe.FullName
    }
    $stage='runtime'
    $lines=@(Invoke-BeProcess $exe @($mode) 30 -SlotWaitSeconds 25)
    if ($lines.Count -ne 1) { throw 'Missing runtime report' }
    $result=$lines[0] | ConvertFrom-Json -AsHashtable -DateKind String
    if ($result.format -cne 'be.desktop-runtime/1' -or $result.ok -isnot [bool] -or
        ($Context -and $result.ok -and ($result.context -cne 'current' -or $result.readback -cne 'rgba8'))) {
        throw 'Unexpected runtime report'
    }
    if ($origin -eq 'Source') {
        $result.gui=$binding.Tag
        $result.probe=$exe
        $result.sha256=$built.Sha256
    }
} catch {
    $recovery=@{
        binary='Check the installed probe and its trusted release digest.'
        compiler='Select the matching local Wang compiler or use a verified prebuilt probe.'
        'gui-cache'='Restore the locked wang-gui package or use a verified prebuilt probe.'
        build='Check native build inputs and the local ABI.'
        runtime='Check executable architecture, runtime libraries and graphics driver.'
    }
    Write-Verbose $_.Exception.Message
    $result=[ordered]@{format='be.desktop-runtime/1';ok=$false;code=$stage;recovery=$recovery[$stage];context='untested';readback='untested'}
}
$result.origin=$origin
$result | ConvertTo-Json -Compress -Depth 4
