#requires -Version 7.5
# Only use on your own freshly exported project. A digest is not a signature.
param([Parameter(Mandatory)][string]$Export,[string]$Sha256,[switch]$Open,[string]$Cli)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wechat-ide-status.ps1"

function Get-PlainPath([string]$Path) {
    $item=Get-Item -LiteralPath $Path -Force
    if ($item.PSProvider.Name -ne 'FileSystem') { throw 'Expected filesystem path' }
    for ($dir=$item.FullName; $dir; $dir=[IO.Path]::GetDirectoryName($dir)) {
        if ([IO.File]::GetAttributes($dir) -band [IO.FileAttributes]::ReparsePoint) {
            throw 'Linked IDE path not allowed'
        }
    }
    return $item.FullName
}
function Read-Export([string]$Directory) {
    $parser=if ([IO.File]::Exists("$Directory/display.bin")) {'display/package.mjs'} else {'package.mjs'}
    $raw=& node "$PSScriptRoot/../minigame/$parser" --inspect $Directory wechat 2>$null
    if ($LASTEXITCODE) { throw 'WeChat export rejected; use a fresh, unmodified export' }
    $info=$raw | ConvertFrom-Json
    if ($info.platform -cne 'wechat' -or $info.backend -cnotin 'auto','webgpu','webgl2') { throw 'Expected WeChat export' }
    return $info
}
function Invoke-LocalIDE([string]$Program,[string]$Command,[string]$Directory) {
    $options=@($Command,'--lang','en')
    if ($Command -eq 'open') { $options+=@('--project',$Directory) }
    # No login, preview/upload, protocol keys or token arguments. Only the
    # user's existing IDE session is eligible for local handoff.
    $PSNativeCommandUseErrorActionPreference=$false
    $result=& $Program @options 2>&1 | Out-String
    Get-WeChatCliStatus -Command $Command -Text $result -ExitCode $LASTEXITCODE
}
$dir=Get-PlainPath $Export
$info=Read-Export $dir
if ($Open -or $PSBoundParameters.ContainsKey('Sha256')) {
    if ($Sha256 -notmatch '\A[0-9a-f]{64}\z' -or $Sha256 -ne $info.sha256) {
        throw 'Expected matching SHA256 from the trusted export'
    }
}
$status=if ($info.localOnly) { 'local-only' } else { 'configured' }
if ($Open) {
    if ($info.localOnly) { throw 'Missing WeChat Mini Game AppID; export again with -AppId or minigame.settings.json' }
    if ($IsMacOS) {
        if (!$Cli) { $Cli='/Applications/wechatwebdevtools.app/Contents/MacOS/cli' }
        if (!$Cli.EndsWith('/wechatwebdevtools.app/Contents/MacOS/cli',[StringComparison]::Ordinal) -or
            ![IO.Path]::IsPathFullyQualified($Cli)) { throw 'Specify the installed WeChat IDE macOS CLI absolute path' }
    } elseif (!$IsWindows -or !$Cli -or ![IO.Path]::IsPathFullyQualified($Cli) -or
        [IO.Path]::GetFileName($Cli) -ine 'cli.bat') { throw 'Specify the installed Windows IDE -Cli absolute path to cli.bat' }
    $program=Get-PlainPath $Cli
    # cli.bat expands its arguments a second time. Limit both paths before
    # dispatch; never build a command string from project input.
    foreach ($path in $program,$dir) {
        if (($IsWindows -and $path -notmatch '^[A-Za-z]:\\') -or $path -match '[\p{Cc}"&|<>^%!()]') {
            throw 'Use plain local IDE and export paths without shell metacharacters'
        }
    }
    if ($program.StartsWith($dir+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)) { throw 'CLI cannot be part of the game' }
    $login=Invoke-LocalIDE $program islogin $dir
    if ($login -ne 'logged-in') { throw "WeChat IDE login not confirmed: $login" }
    if ((Read-Export $dir).sha256 -ne $Sha256) { throw 'Export SHA256 changed during login check' }
    $status=Invoke-LocalIDE $program open $dir
    if ($status -ne 'open-requested') { throw "WeChat IDE open not confirmed: $status" }
}
[ordered]@{platform=$info.platform;backend=$info.backend;localOnly=$info.localOnly;sha256=$info.sha256;
    status=$status;runtimeVerified=$false} | ConvertTo-Json -Compress
