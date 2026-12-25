#requires -Version 7.5
# BlackEngine headless build / CI / self-update shell entry.
# All validation, routing, job state and policy decisions live in pure Wang sources.
param(
    [ValidateSet('','plan','pack','project','verify','check','latest','update','rollback')][string]$Action = '',
    [string]$Job = '',
    [string]$Target = '',
    [string]$Version = '',
    [string]$Project = '',
    [string]$Out = '',
    [switch]$Plan,
    [switch]$Msi,
    [switch]$NoModel,
    [switch]$NoDownloader,
    [string]$InstallRoot = '',
    [string]$Api = '',
    [string]$ReleaseBase = '',
    [string]$Sums = '',
    [switch]$Check,
    [switch]$Latest,
    [switch]$DryRun
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
. "$root/scripts/guard.ps1"
$wang = Get-Wang
$mode = $Action
if ($Job) { $mode = 'job' }
if ($mode -eq 'plan') { $Plan = $true }
if ($Plan -and $mode -eq '') { $mode = 'plan' }
if ($Check -or $Latest) { $mode = 'check' }

if ($mode -in @('check','latest','update','rollback')) {
    $cliArgs = @('run', 'src/tools/SelfUpdate.wang', '--', $mode)
    if ($Version) { $cliArgs += $Version }
    if ($InstallRoot) { $cliArgs += @('--install-root', [IO.Path]::GetFullPath($InstallRoot, (Get-Location).Path)) }
    if ($Api) { $cliArgs += @('--api', $Api) }
    if ($ReleaseBase) { $cliArgs += @('--release-base', $ReleaseBase) }
    if ($Sums) { $cliArgs += @('--sums', $Sums) }
    if ($DryRun) { $cliArgs += '--dry-run' }
    Push-Location -LiteralPath $root
    try { Invoke-BeProcess $wang $cliArgs 600 -SlotWaitSeconds 30 }
    catch {
        $msg = $_.Exception.Message
        [Console]::Error.WriteLine($msg)
        if ($msg -match 'exit code (\d+)') { exit ([int]$Matches[1]) }
        exit 5
    }
    finally { Pop-Location }
    exit 0
}

$build = Invoke-BeBuildBin -Wang $wang -Root $root -Entry 'src/tools/BuildCli.wang' `
    -OutDir (Join-Path $root 'build/be-tools/build-cli') `
    -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300 -SlotWaitSeconds 30 -RequireOwnership
$cliArgs = [Collections.Generic.List[string]]::new()
if ($Job) {
    $jobDir = [IO.Path]::GetFullPath($Job, (Get-Location).Path)
    $cliArgs.Add('--job')
    $cliArgs.Add($jobDir)
} else {
    $cliArgs.Add('--action')
    $cliArgs.Add($mode)
    if ($Target) { $cliArgs.Add('--target'); $cliArgs.Add($Target) }
    if ($Version) { $cliArgs.Add('--version'); $cliArgs.Add($Version) }
    if ($Project) { $cliArgs.Add('--project'); $cliArgs.Add([IO.Path]::GetFullPath($Project, (Get-Location).Path)) }
    if ($Out) { $cliArgs.Add('--out'); $cliArgs.Add($Out) }
    if ($Plan) { $cliArgs.Add('--plan') }
    if ($Msi) { $cliArgs.Add('--msi') }
    if ($NoModel) { $cliArgs.Add('--no-model') }
    if ($NoDownloader) { $cliArgs.Add('--no-downloader') }
}
Push-Location -LiteralPath $root
try { Invoke-BeProcess $build.Exe.FullName $cliArgs 3600 -SlotWaitSeconds 30 }
catch {
    $msg = $_.Exception.Message
    [Console]::Error.WriteLine($msg)
    if ($msg -match 'exit code (\d+)') { exit ([int]$Matches[1]) }
    exit 4
}
finally { Pop-Location }
exit 0
