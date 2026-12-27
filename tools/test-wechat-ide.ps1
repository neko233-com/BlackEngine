#requires -Version 7.5
# Offline only. Supply a pristine, trusted local-only WeChat export.
param([Parameter(Mandatory)][string]$Export)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wechat-ide-status.ps1"
$preflight="$PSScriptRoot/wechat-ide.ps1"
$statusChecks=0
$rejections=0

function Assert-Status([string]$Command,[string]$Text,[int]$ExitCode,[string]$Expected) {
    $result=@(Get-WeChatCliStatus -Command $Command -Text $Text -ExitCode $ExitCode)
    if ($result.Count -ne 1 -or $result[0] -isnot [string] -or $result[0] -cne $Expected) {
        throw "Unexpected $Command classification at case $statusChecks (expected $Expected)"
    }
    $script:statusChecks++
}
function Refuse([scriptblock]$Action,[string]$Pattern) {
    try { $null=& $Action } catch {
        if ($_.Exception.Message -notmatch $Pattern) { throw "Expected a preflight refusal about $Pattern" }
        $script:rejections++
        return
    }
    throw "Missing preflight refusal about $Pattern"
}
function Check-Preflight([string]$Path,[bool]$LocalOnly) {
    $summary=& node "$PSScriptRoot/../minigame/package.mjs" --inspect $Path wechat 2>$null
    if ($LASTEXITCODE) { throw 'Invalid test fixture: expected a pristine WeChat export' }
    $package=$summary | ConvertFrom-Json
    if ($package.localOnly -ne $LocalOnly) { throw 'Unexpected AppID state in test fixture' }
    $expected=if ($LocalOnly) { 'local-only' } else { 'configured' }
    $result=@(& $preflight -Export $Path)
    if ($result.Count -ne 1 -or $result[0] -isnot [string]) { throw 'Expected one preflight JSON report' }
    $info=$result[0] | ConvertFrom-Json
    if ($info.platform -cne 'wechat' -or $info.backend -cne $package.backend -or
        $info.localOnly -isnot [bool] -or $info.localOnly -ne $LocalOnly -or
        $info.sha256 -cne $package.sha256 -or $info.status -cne $expected -or
        $info.runtimeVerified -isnot [bool] -or $info.runtimeVerified) {
        throw "Incorrect $expected preflight report"
    }
    $info.sha256
}

# Synthetic messages only. A zero process exit code alone is not evidence of success.
Assert-Status islogin '{"login":true}' 0 logged-in
Assert-Status islogin '{"login":false}' 0 signed-out
Assert-Status islogin '[error] IDE service port disabled' 0 service-port-disabled
Assert-Status open '[error] 工具的服务端口已关闭' 1 service-port-disabled
Assert-Status islogin '{"login":true}' 1 failed
Assert-Status islogin '{"login":"true"}' 0 unconfirmed
Assert-Status islogin '{"login":true,"login":false}' 0 unconfirmed
Assert-Status islogin '' 0 unconfirmed
Assert-Status open '[success] open' 0 open-requested
Assert-Status open '✔ open' 0 open-requested
Assert-Status open '✔ open' 1 failed
Assert-Status open '✔ open-other' 0 unconfirmed
Assert-Status open "`e[32m[success]`e[0m open" 0 open-requested
Assert-Status open '[success] open' 1 failed
Assert-Status open '[error] open failed' 0 failed
Assert-Status open "[success] starting`n[error] open failed" 0 failed
Assert-Status open '[error] Error: 不存在此 AppID 请检查后重新输入 (code 101)' 0 failed
foreach ($code in 0,1) {
    Assert-Status open '[error] Error: 不存在此 AppID 请检查后重新输入 (code 10)' $code appid-rejected
}
Assert-Status open '' 0 unconfirmed
Assert-Status open 'unknown output' 0 unconfirmed
Assert-Status open '' 1 failed

if (![IO.Path]::IsPathFullyQualified($Export)) { throw 'Supply an absolute path to a local-only WeChat export' }
$digest=Check-Preflight $Export $true
$root=[IO.Directory]::CreateDirectory("$PSScriptRoot/../build/mini-games/$([guid]::NewGuid().ToString('N'))").FullName
$copy=Join-Path $root '微信 离线副本'
Copy-Item -LiteralPath $Export -Destination $copy -Recurse
# Every open request targets an unconfigured copy and a nonexistent CLI.
$missingCli=Join-Path $root 'absent/cli.bat'
$mismatch=if ($digest -ceq ('0'*64)) { '1'*64 } else { '0'*64 }
Refuse { & $preflight -Export $copy -Open -Cli $missingCli } 'SHA256'
Refuse { & $preflight -Export $copy -Open -Sha256 $mismatch -Cli $missingCli } 'SHA256'
Refuse { & $preflight -Export $copy -Open -Sha256 $digest -Cli $missingCli } 'AppID'

# Format-only fixture. Preserve the exporter's exact JSON whitespace and UTF-8.
$file=Join-Path $copy 'project.config.json'
$config=[IO.File]::ReadAllText($file)
$pos=$config.LastIndexOf("`n}",[StringComparison]::Ordinal)
if ($pos -lt 0) { throw 'Unexpected package metadata format' }
try {
    [IO.File]::WriteAllText($file,$config.Insert($pos,(",`n"+'  "appid": "wx0000000000000000"')))
    $configured=Check-Preflight $copy $false
    if ($configured -ceq $digest) { throw 'Configured fixture retained the original digest' }
    Refuse { & $preflight -Export $copy -Sha256 $digest } 'SHA256'
    $checked=(& $preflight -Export $copy -Sha256 $configured) | ConvertFrom-Json
    if ($checked.status -cne 'configured' -or $checked.runtimeVerified) { throw 'Checked export misreported as verified' }
    [IO.File]::WriteAllText($file,'{}')
    Refuse { & $preflight -Export $copy } 'export rejected'
} finally {
    [IO.File]::WriteAllText($file,$config)
}

[ordered]@{statusChecks=$statusChecks;rejected=$rejections;localOnly=$true;configuredFixture=$true;
    ideInvoked=$false;runtimeVerified=$false} | ConvertTo-Json -Compress
