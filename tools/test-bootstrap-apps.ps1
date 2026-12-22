#requires -Version 7.7
# Use only a previously built and reviewed local DesktopRuntimeProbe.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Probe,[Parameter(Mandatory)][string]$ProbeSha256,[string]$Wang)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../scripts/guard.ps1"
. "$PSScriptRoot/resolve-gui.ps1"
. "$PSScriptRoot/bootstrap/runtime.ps1"
. "$PSScriptRoot/bootstrap/apps.ps1"
if (!$Wang) { $Wang=Get-Wang }
function Assert-AppRejected([scriptblock]$Action,[string]$Reason) {
    try { $null=& $Action } catch { if ($_.Exception.Message -match $Reason) { return }; throw }
    throw "Expected rejection: $Reason"
}
$run=New-BeRunCache
$before=@($env:PATH,$env:WANG_EXE,$env:WANG_HOME,$env:CC)
try {
    $base=$run.FullName
    $dest=Join-Path $base 'offline 安装'
    $entry="$PSScriptRoot/bootstrap.ps1"
    $argsStage=@{Action='Stage';Root=$dest;Wang=$Wang}
    Assert-AppRejected { & $entry @argsStage -Probe $Probe -ProbeSha256 ('0'*64) } 'hash'
    Assert-AppRejected { & $entry @argsStage -EditorExe $Probe } 'sha256'
    Assert-AppRejected { & $entry @argsStage -Apps @{'../unlisted'=@{path=$Probe;sha256=$ProbeSha256}} } 'unknown'
    Assert-AppRejected { & $entry @argsStage -Apps @{model=@{path=$entry;sha256=(Get-BeRuntimeHash $entry)}} } 'target'
    if (Test-Path -LiteralPath $dest) { throw 'Unverified binaries were staged' }
    # A second local copy exercises generic app registration only. Never invoke it as a model.
    $apps=@{model=@{path=$Probe;sha256=$ProbeSha256}}
    $stage=& $entry @argsStage -Probe $Probe -ProbeSha256 $ProbeSha256 -Apps $apps | ConvertFrom-Json
    $env:PATH=[IO.Directory]::CreateDirectory("$base/empty").FullName
    $env:WANG_HOME=$null
    $env:WANG_EXE=$null
    $env:CC=$null
    $config=@{Root="$base/cache";Bundle=$dest;Offline=$true}
    $lock=Get-Content -LiteralPath $stage.manifest -Raw | ConvertFrom-Json
    $compiler=Join-Path $dest $lock.wang.file
    [IO.File]::Move($compiler,"$base/held")
    $app=Get-BeBundledApp -Name probe -Bundle $dest
    if (!$app -or $app.sha256 -ne $ProbeSha256 -or $app.target -cne $stage.target -or
        (Get-BeBundledApp -Name editor -Bundle $dest)) { throw 'Unexpected application inventory' }
    Push-Location $base
    try {
        $report=& "$PSScriptRoot/desktop-runtime.ps1" -Probe $app.path -Sha256 $app.sha256 | ConvertFrom-Json
        if ($report.origin -cne 'Installed' -or $report.format -cne 'be.desktop-runtime/1' -or $report.code -in 'binary','runtime') {
            throw "Prebuilt probe did not run: $report"
        }
    } finally { Pop-Location }
    if ([IO.Path]::Exists($config.Root) -or [IO.Path]::Exists($compiler)) { throw 'Prebuilt application prepared a compiler' }
    [IO.File]::Move("$base/held",$compiler)
    $prepared=& $entry -Action Prepare @config | ConvertFrom-Json
    $checked=& $entry -Action Verify @config | ConvertFrom-Json
    if ($prepared.apps.probe.path -cne $app.path -or $checked.apps.model.sha256 -ne $app.sha256) { throw 'Inconsistent staged apps' }
    $bytes=[IO.File]::ReadAllBytes($app.path)
    $bytes[$bytes.Length-1]=$bytes[$bytes.Length-1] -bxor 1
    [IO.File]::Move($app.path,"$base/original")
    Assert-AppRejected { Get-BeBundledApp -Name probe -Bundle $dest } 'missing'
    if (!$IsWindows) {
        $null=[IO.File]::CreateSymbolicLink($app.path,"$base/original")
        try { Assert-AppRejected { Get-BeBundledApp -Name probe -Bundle $dest } 'Linked' }
        finally { [IO.File]::Delete($app.path) }
    }
    [IO.File]::WriteAllBytes($app.path,$bytes)
    Assert-AppRejected { Get-BeBundledApp -Name probe -Bundle $dest } 'hash'
    Assert-AppRejected { & $entry -Action Verify @config } 'hash'
    Assert-AppRejected { & $entry -Action Prepare @config } 'hash'
    [ordered]@{ok=$true;target=$app.target;offline=$true;origin=$report.origin;status=$report.ok;code=$report.code;backend=$report.backend
        context=$report.context;compiler=$false;git=$false;cc=$false;corruptionRejected=$true} | ConvertTo-Json -Compress
} finally {
    $env:PATH,$env:WANG_EXE,$env:WANG_HOME,$env:CC=$before
    Close-BeRunCache $run
}
