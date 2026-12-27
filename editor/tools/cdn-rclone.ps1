#requires -Version 7.7
# Built-in adapter. Copy this file to BLACKENGINE_CDN_ADAPTERS/<name>.ps1
# to customize a single site without changing the Editor or its other sites.
param([Parameter(Mandatory)][string]$Request)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$job=[IO.File]::ReadAllText($Request) | ConvertFrom-Json -AsHashtable -DateKind String
if ($job.format -cne 'be.cdn-upload/1') {throw 'Unsupported CDN upload contract'}
$site=$job.site
$target="$($site.remote):$($site.bucket)"
if ($site.prefix) {$target+="/$($site.prefix)"}
# Every batch is a fresh, private directory containing only the planned files.
# Never sync/delete or skip same-sized replacements based on timestamps.
$options=@('copy',$job.directory,$target,'--no-traverse','--ignore-times','--ask-password=false','--retries=3')
if ($job.phase -ceq 'release') {$options+=@('--header-upload','Cache-Control: no-cache')}
if ($site.provider -cne 'google') {
    $options+='--s3-no-check-bucket'
    switch -CaseSensitive ($site.provider) {
        'aliyun'     {$options+=@('--s3-provider=Alibaba','--s3-force-path-style=false')}
        'volcengine' {$options+=@('--s3-provider=Other','--s3-force-path-style=false','--s3-list-version=2','--s3-disable-http2')}
        'tencent'    {$options+=@('--s3-provider=TencentCOS','--s3-force-path-style=false')}
        'aws'        {$options+='--s3-provider=AWS'}
        's3'         {} # Keep the provider selected by the user's remote.
        default      {throw 'Unsupported CDN provider'}
    }
} else {
    $options+='--gcs-no-check-bucket'
}
$binary=$env:BLACKENGINE_RCLONE
if (!$binary -or ![IO.Path]::IsPathFullyQualified($binary) -or ![IO.File]::Exists($binary)) {exit 127}
& $binary @options
exit $LASTEXITCODE
