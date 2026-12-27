#requires -Version 7.7
[CmdletBinding()]
param(
    [Parameter(Position=0)][ValidateSet('check','verify','run')][string]$Action = 'check',
    [Parameter(Position=1)][ValidateSet('all','game','gateway')][string]$Role = 'all',
    [Parameter(Position=2)][string]$ServerRoot
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
. "$root/scripts/guard.ps1"
$wang = Get-Wang
$inside = Join-Path $root 'packages/BlackEngine-SimpleCloudServer'
if ($Action -ceq 'check' -or $Action -ceq 'verify') {
    Push-Location -LiteralPath $inside
    try {
        Invoke-BeProcess $wang @('check','src/Lib.wang','--ownership') 60 -SlotWaitSeconds 20
        if (Test-Path -LiteralPath (Join-Path $inside 'tests') -PathType Container) {
            Invoke-BeProcess $wang @('test','tests','--strict','--quiet','-j','4') 90 -SlotWaitSeconds 20
            Invoke-BeProcess $wang @('test','tests','--strict','--quiet','-j','4','--native') 120 -SlotWaitSeconds 20
        }
    } finally { Pop-Location }
    if ($Action -ceq 'check') { return }
}
if (!$ServerRoot) { $ServerRoot = Join-Path $root '../server-game-any' }
$server = Get-Item -LiteralPath $ServerRoot -ErrorAction SilentlyContinue
if (!$server -or !$server.PSIsContainer -or
    !(Test-Path -LiteralPath "$($server.FullName)/scripts/build.ps1" -PathType Leaf)) {
    throw 'Expected the local server-game-any checkout. Pass its directory as the third cloud argument.'
}
$path = $server.FullName
if ($Action -ceq 'verify') {
    foreach ($relative in @('src/Wire.wang','schema/game_server.proto','vendor/bytemsg233/GameProtocol.wang',
        'vendor/wang-protobuf/src/lib.wang','vendor/wang-bytes/src/lib.wang')) {
        $serverHash=(Get-FileHash -LiteralPath (Join-Path $path $relative) -Algorithm SHA256).Hash
        $engineHash=(Get-FileHash -LiteralPath (Join-Path $inside $relative) -Algorithm SHA256).Hash
        if($serverHash -cne $engineHash){throw "Simple Cloud Server protocol snapshot differs: $relative"}
    }
}
$lines = @(pwsh -NoProfile -File "$path/scripts/build.ps1" -Mode local -WangExe $wang)
if ($LASTEXITCODE) { throw "Server native build failed ($LASTEXITCODE)" }
if (!$lines.Count) { throw 'Server build returned no receipt' }
$report = $lines[-1] | ConvertFrom-Json
if (!$report.binary -or !(Test-Path -LiteralPath $report.binary -PathType Leaf)) { throw 'Server build returned no native executable' }
if ($Action -ceq 'run') {
    $profile = if ($Role -ceq 'all') { 'local' } else { $Role }
    Push-Location -LiteralPath $path
    try {
        & $report.binary --config "config/$profile.yaml"
        if ($LASTEXITCODE) { throw "Game validation server exited $LASTEXITCODE" }
    } finally { Pop-Location }
    return
}
$run = New-BeRunCache
try {
    Push-Location -LiteralPath $inside
    try {
        $buildRequest = @{Wang=$wang;Root=$inside;Entry="$inside/tools/ServiceProbe.wang";RequireOwnership=$true
            OutDir="$($run.FullName)/probe";TimeoutSeconds=90;SlotWaitSeconds=25;ExtraArgs=@('--backend','native','--no-plugins')}
        $probe = Invoke-BeBuildBin @buildRequest
    } finally { Pop-Location }
    & "$path/scripts/smoke.ps1" -Binary $report.binary -WangExe $wang -BlackEngineProbe $probe.Exe.FullName
} finally { Close-BeRunCache $run }
