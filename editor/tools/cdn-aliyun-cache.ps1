#requires -Version 7.7
# Uses the locally configured Alibaba Cloud CLI identity.
param([Parameter(Mandatory)][string]$Request)
$ErrorActionPreference='Stop'
$job=[IO.File]::ReadAllText($Request) | ConvertFrom-Json -AsHashtable -DateKind String
$cli=$env:BLACKENGINE_ALIYUN
if (!$cli -or ![IO.Path]::IsPathFullyQualified($cli) -or ![IO.File]::Exists($cli)) {exit 127}
$operation=switch ($job.phase) {
    'refresh' {'RefreshObjectCaches'}
    'preheat' {'PushObjectCache'}
    default {throw 'Expected refresh or preheat'}
}
for ($i=0;$i -lt $job.urls.Count;$i+=10) {
    $last=[Math]::Min($i+9,$job.urls.Count-1)
    $paths=$job.urls[$i..$last] -join "`n"
    & $cli cdn $operation --ObjectPath $paths
    if ($LASTEXITCODE) {exit $LASTEXITCODE}
}
