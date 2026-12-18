#requires -Version 7.5
# BlackEngine built-in local hot-update / CDN HTTP(S) server (loopback by default).
param(
    [Alias('Directory')][string]$Root,
    [string]$Project,
    [string[]]$Mount=@(),
    [ValidateSet('auto','feed','cdn','static')][string]$Mode='auto',
    [ValidateRange(1024,65535)][int]$Port=6570,
    [string]$Bind='127.0.0.1',
    [string]$Certificate,
    [string]$PrivateKeyFile,
    [ValidateRange(0,31536000)][int]$MaxAge=0,
    [switch]$AllowLan,
    [switch]$Quiet,
    [int]$OwnerPid=0,
    [string[]]$CliArgs=@()
)
$ErrorActionPreference='Stop'
if ($CliArgs.Count) {
    $bound=@{}
    $mountList=@()
    $state=@{Index=0}
    function Read-Next([string]$Name) {
        if ($state.Index+1 -ge $CliArgs.Count) { throw "Missing value for $Name" }
        $state.Index++
        return [string]$CliArgs[$state.Index]
    }
    for ($state.Index=0; $state.Index -lt $CliArgs.Count; $state.Index++) {
        $token=[string]$CliArgs[$state.Index]
        if ($token -cnotmatch '^--?([A-Za-z][A-Za-z0-9]*)$') { throw "Unknown serve argument: $token" }
        switch ($Matches[1].ToLowerInvariant()) {
            { $_ -in 'root','directory' } { $bound.Root=Read-Next $token }
            'project' { $bound.Project=Read-Next $token }
            'mount' { $mountList += Read-Next $token }
            'mode' { $bound.Mode=Read-Next $token }
            'port' { $bound.Port=[int](Read-Next $token) }
            { $_ -in 'bind','host' } { $bound.Bind=Read-Next $token }
            { $_ -in 'certificate','cert' } { $bound.Certificate=Read-Next $token }
            { $_ -in 'privatekeyfile','privatekey','key' } { $bound.PrivateKeyFile=Read-Next $token }
            'maxage' { $bound.MaxAge=[int](Read-Next $token) }
            'ownerpid' { $bound.OwnerPid=[int](Read-Next $token) }
            'allowlan' { $bound.AllowLan=$true }
            'quiet' { $bound.Quiet=$true }
            default { throw "Unknown serve argument: $token" }
        }
    }
    if ($mountList.Count) { $bound.Mount=$mountList }
    & $PSCommandPath @bound
    return
}
if ([bool]$Certificate -ne [bool]$PrivateKeyFile) { throw 'Specify both -Certificate and -PrivateKeyFile or neither' }
if (!$Root -and !$Mount.Count -and $Project) {
    $proj=Get-Item -LiteralPath $Project -Force
    if (!$proj.PSIsContainer -or $proj.LinkType) { throw "Expected a physical project directory: $Project" }
    $Root=Join-Path $proj.FullName '.local-cdn-server'
    if (!(Test-Path -LiteralPath $Root -PathType Container)) { [void](New-Item -ItemType Directory -Path $Root) }
}
if (!$Root -and !$Mount.Count) { throw 'Specify -Project, -Root or at least one -Mount [mode:]PREFIX=DIR' }
$cli=@("$PSScriptRoot/hot-server.mjs")
if ($Root) {
    $item=Get-Item -LiteralPath $Root -Force
    if (!$item.PSIsContainer -or $item.LinkType) { throw "Expected a physical local directory: $Root" }
    $cli+=@('--root',$item.FullName)
}
foreach ($entry in $Mount) { $cli+=@('--mount',$entry) }
$cli+=@('--mode',$Mode.ToLowerInvariant(),'--port',"$Port",'--host',$Bind,'--max-age',"$MaxAge")
if ($Certificate) {
    $cli+=@('--cert',(Get-Item -LiteralPath $Certificate).FullName,'--key',(Get-Item -LiteralPath $PrivateKeyFile).FullName)
}
if ($AllowLan) { $cli+='--allow-lan' }
if ($Quiet) { $cli+='--quiet' }
if ($OwnerPid -gt 0) { $cli+=@('--owner',"$OwnerPid") }
& node @cli
if ($LASTEXITCODE) { throw 'Hot server failed' }