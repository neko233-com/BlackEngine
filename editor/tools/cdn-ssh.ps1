#requires -Version 7.7
# A machine alias selects one pinned host and one account. Never switch hosts
# or retry a partially written batch as another identity.
param([Parameter(Mandatory)][string]$Request)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$job=[IO.File]::ReadAllText($Request) | ConvertFrom-Json -AsHashtable -DateKind String
$site=$job.site
$machine=$job.machine
$binary=$env:BLACKENGINE_RCLONE
if (!$binary -or ![IO.Path]::IsPathFullyQualified($binary) -or ![IO.File]::Exists($binary)) {exit 127}
$options=@('copy',$job.directory,":sftp:$($machine.root.TrimEnd('/'))/$($site.bucket)/$($site.prefix)",
    '--ignore-times','--no-traverse','--ask-password=false','--retries=1','--low-level-retries=1',
    '--sftp-shell-type=none','--sftp-disable-hashcheck','--sftp-host',$machine.host,'--sftp-port',"$($machine.port)",
    '--sftp-user',$machine.user,'--sftp-known-hosts-file',$machine.knownHosts)
# Clear inherited SFTP overrides. Host, identity and host verification are
# supplied only by the selected machine record.
foreach ($item in Get-ChildItem Env:RCLONE_SFTP_*) {[Environment]::SetEnvironmentVariable($item.Name,$null)}
$env:SSH_AUTH_SOCK=$null
$var='BLACKENGINE_CDN_PASSWORD_'+$site.remote.ToUpperInvariant().Replace('-','_')
$password=[Environment]::GetEnvironmentVariable($var)
[Environment]::SetEnvironmentVariable($var,$null)
foreach ($method in $site.auth.Split(',')) {
    $env:RCLONE_SFTP_PASS=$null
    $env:RCLONE_SFTP_KEY_FILE=$null
    if ($method -ceq 'password') {
        if (!$password) {continue}
        if ($password -match '[\r\n]') {throw 'Invalid SSH password'}
        $encoded=$password | & $binary obscure -
        if ($LASTEXITCODE -or !$encoded) {exit 2}
        $env:RCLONE_SFTP_PASS=$encoded
    } elseif ($method -ceq 'key') {
        if (!$machine['keyFile']) {continue}
        $env:RCLONE_SFTP_KEY_FILE=$machine.keyFile
    } else {throw 'Unknown SSH method'}
    $result=& $binary @options 2>&1
    if (!$LASTEXITCODE) {exit 0}
    if (($result | Out-String) -notmatch 'unable to authenticate|no supported methods remain') {exit 3}
}
exit 4
