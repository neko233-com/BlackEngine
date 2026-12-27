#requires -Version 7.7
# Editor-only. List and Plan never load an adapter or contact a remote.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Project,
    [ValidateSet('List','Plan','Upload','Save','Remove','Target','Local')][string]$Action='List',
    [string]$Site,
    [string]$Artifact,
    [string]$TargetHash,
    [string]$Edit,
    [string]$Expected,
    [switch]$Summary
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/build-helpers.ps1"
trap {
    if (!$Summary) {throw $_}
    $message='Check Editor/cdn.json and the selected build output'
    if ($_.Exception -is [Management.Automation.RuntimeException] -and $_.TargetObject -is [string]) {
        $message=$_.Exception.Message
    }
    [Console]::Error.WriteLine($message)
    exit 1
}



function Assert-Fields($Row,[string[]]$Required,[string[]]$Optional=@()) {
    if ($Row -isnot [Collections.IDictionary]) {throw 'Expected CDN configuration object'}
    foreach ($key in $Required) {
        if (!$Row.Contains($key)) {throw "Missing CDN field: $key"}
    }
    foreach ($key in $Row.psbase.Keys) {
        if ($key -cnotin ($Required+$Optional)) {throw 'Unknown CDN field. Keep credentials outside the project.'}
        if ($key -cne 'sites' -and ($Row[$key] -isnot [string] -or $Row[$key].Length -gt 256)) {
            throw "Invalid CDN field: $key"
        }
    }
}

function Read-Sites($config) {
    Assert-Fields $config @('format','sites')
    if ($config.format -cne 'be.cdn/1' -or $config.sites -isnot [array] -or $config.sites.Count -gt 64) {
        throw 'Expected be.cdn/1 with up to 64 sites'
    }
    $seen=@{}
    $id='\A[a-z][a-z0-9_-]{0,31}\z'
    foreach ($s in $config.sites) {
        Assert-Fields $s @('id','provider','remote','bucket','prefix','baseUrl','source') @('adapter','cache','cacheAdapter','auth')
        if (!$s.Contains('adapter')) {$s.adapter=if ($s.provider -ceq 'ssh') {'ssh'} else {'rclone'}}
        if (!$s.Contains('auth')) {$s.auth='password,key'}
        if (!$s.Contains('cache')) {$s.cache='none'}
        if (!$s.Contains('cacheAdapter')) {$s.cacheAdapter=''}
        if ($s.cache -cnotin 'none','refresh','preheat','both' -or $s.auth -cnotin 'password','key','password,key','key,password' -or
            ($s.cacheAdapter -and $s.cacheAdapter -cnotmatch $id) -or ($s.cache -cne 'none' -and !$s.cacheAdapter) -or
            ($s.adapter -ceq 'ssh' -and $s.provider -cne 'ssh')) {throw 'Invalid SSH strategy or cache adapter'}
        if ($s.id -cnotmatch $id -or $seen.ContainsKey($s.id) -or $s.adapter -cnotmatch $id -or $s.provider -cnotmatch $id) {
            throw 'Invalid or duplicate site id, provider or adapter'
        }
        $seen[$s.id]=$true
        if ($s.adapter -ceq 'rclone' -and $s.provider -cnotin 'aliyun','volcengine','tencent','google','aws','s3') {
            throw 'Unknown provider. Select a custom adapter.'
        }
        if ($s.remote -cnotmatch '\A[A-Za-z][A-Za-z0-9_-]{1,63}\z' -or
            $s.bucket -cnotmatch '\A[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]\z' -or $s.bucket.Contains('..') -or
            ($s.prefix -and $s.prefix -cnotmatch '\A[\w-][\w.-]*(/[\w-][\w.-]*)*\z') -or
            $s.baseUrl -cnotmatch '\Ahttps://[A-Za-z0-9][A-Za-z0-9.-]*[A-Za-z0-9](/[A-Za-z0-9_-][A-Za-z0-9_.-]*)*/?\z' -or
            $s.source -cnotmatch '\A(?:\.local-cdn-server(?:-[a-zA-Z0-9_-]+)?|(?:build|dist)(?:/[a-zA-Z0-9_-][a-zA-Z0-9_.-]*)+)\z' -or
            $s.source -match '(^|/)editor(/|$)|\.(?:/|$)') {throw "Invalid destination or source for $($s.id)"}
        $s
    }
}

# Restrict the input to a single archive or the dependency closure of a known
# root. No recursive project scans. A stale file beside a manifest is ignored.
function Add-ObjectFile([string]$Name,[string]$Phase,[string]$Hash='',[long]$Size=-1) {
    if ($Name -match '(^|/)(_|PM/)') {throw 'Editor-only CDN input'}
    $path=Join-Path $source $Name
    Assert-Physical $path $false
    $length=[IO.FileInfo]::new($path).Length
    $digest=(Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant()
    if (!$length -or ($Hash -and $digest -cne $Hash) -or ($Size -ge 0 -and $length -ne $Size)) {
        throw "Invalid size or SHA-256: $Name"
    }
    $objects.Add([ordered]@{phase=$Phase;path=$Name;size=$length;sha256=$digest})
}

function Add-Remote {
    $data=Read-Data "$source/manifest.json" 4194304
    $manifest=$data | ConvertFrom-Json -AsHashtable -DateKind String
    if ($manifest.format -cne 'be.remote-manifest/1' -or $manifest.version -cnotmatch '\A[a-f0-9]{64}\z' -or
        $manifest.bundles -isnot [array] -or $manifest.bundles.Count -notin 1..64) {throw 'Expected a bundled remote manifest (remote.bundle=true)'}
    $seen=@{}
    foreach ($row in $manifest.bundles) {
        if ($row.path -isnot [string] -or $row.path -cnotmatch '\Abundles/[a-zA-Z0-9_.-]{1,80}\.assetbundle\z' -or
            $seen.ContainsKey($row.path) -or $row.size -isnot [long] -or $row.size -le 0 -or
            $row.sha256 -isnot [string] -or $row.sha256 -cnotmatch '\A[a-f0-9]{64}\z') {throw 'Invalid or duplicate AB entry'}
        $seen[$row.path]=$true
        Add-ObjectFile $row.path 'assets' $row.sha256 $row.size
    }
    Add-ObjectFile 'manifest.json' 'release' (Get-TextHash $data)
}


function Add-Feed {
    $entry=Read-Data "$source/bundle.txt" 1024
    if ($entry -cnotmatch '\ABE4:[1-9][0-9]*:([a-f0-9]{64}):[A-Za-z0-9+/]{86}==\z') {throw 'Expected BE4 bundle.txt'}
    $digest=$Matches[1]
    $catalog=Read-Data "$source/$digest.becat" 262144
    if ((Get-TextHash $catalog) -cne $digest) {throw 'Catalog digest mismatch'}
    $chunks=[Collections.Generic.HashSet[string]]::new()
    $rows=$catalog.Split("`n")
    if ($rows[0] -cnotmatch '\A(?:BPK[1-4]|BPQ1):') {throw 'Unsupported bundle catalog'}
    foreach ($row in $rows[1..($rows.Count-1)]) {
        if ($row.StartsWith('P:')) {continue}
        if ($row -cnotmatch '\A(?:A:[^:]+:)?BE[1235]:[0-9]+:([a-f0-9]{64}(?:,[a-f0-9]{64})*)\z') {throw 'Invalid chunk list'}
        foreach ($chunk in $Matches[1].Split(',')) {
            if ($chunks.Add($chunk)) {Add-ObjectFile "$chunk.bechunk" 'assets' $chunk}
        }
    }
    if (!$chunks.Count) {throw 'Empty catalog'}
    Add-ObjectFile "$digest.becat" 'catalog' $digest
    Add-ObjectFile 'bundle.txt' 'release' (Get-TextHash $entry)
}


function Get-Adapter([string]$Name,[bool]$Cache) {
    if (!$Cache -and $Name -cin 'rclone','ssh') {return "$PSScriptRoot/cdn-$Name.ps1"}
    if ($Cache -and $Name -ceq 'aliyun') {return "$PSScriptRoot/cdn-aliyun-cache.ps1"}
    $dir=$env:BLACKENGINE_CDN_ADAPTERS
    if (!$dir) {throw 'Set BLACKENGINE_CDN_ADAPTERS to your trusted adapter directory'}
    $path="$dir/$Name.ps1"
    Assert-OutsideProject $path
    return [IO.Path]::GetFullPath($path)
}

function Read-Machine {
    $dir=$env:BLACKENGINE_CDN_MACHINES
    if (!$dir) {throw 'Set BLACKENGINE_CDN_MACHINES to your SSH profile directory'}
    $path="$dir/$($selected.remote).json"
    Assert-OutsideProject $path
    $m=Read-Data $path 4096 | ConvertFrom-Json -AsHashtable -DateKind String
    Assert-Fields $m @('host','user','root','knownHosts') @('port','keyFile')
    if (!$m.Contains('port')) {$m.port='22'}
    if ($m.host -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9.-]*\z' -or $m.user -cnotmatch '\A[\w.-]+\z' -or
        $m.root -cnotmatch '\A/(?:[\w-][\w.-]*/?)*\z' -or $m.port -cnotmatch '\A[0-9]{1,5}\z' -or
        [int]$m.port -lt 1 -or [int]$m.port -gt 65535) {throw 'Invalid SSH host, account, directory or port'}
    foreach ($file in $m.knownHosts,$m['keyFile']) {
        if ($file) {Assert-OutsideProject $file;Assert-Physical $file $false}
    }
    if (!$m.knownHosts) {throw 'A verified SSH known_hosts file is required'}
    return $m
}


function Send-Release {
    # Upload only the frozen plan. Publish the entry point last and run cache
    # operations only when all origin phases have succeeded.
    $stage=[IO.Directory]::CreateTempSubdirectory('be-cdn-')
    try {
        foreach ($file in $objects) {
            $dest=Join-Path $stage.FullName $file.phase $file.path
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))
            [IO.File]::Copy((Join-Path $source $file.path),$dest)
            if ((Get-FileHash -LiteralPath $dest).Hash -ne $file.sha256) {throw 'Build changed, preview again'}
        }
        foreach ($phase in 'assets','catalog','release','refresh','preheat') {
            $folder=Join-Path $stage.FullName $phase
            $request=Join-Path $stage.FullName 'request.json'
            $body=[ordered]@{format='be.cdn-upload/1';site=$selected;phase=$phase}
            if ($phase -in 'refresh','preheat') {
                if ($selected.cache -cnotin $phase,'both') {continue}
                $handler=$handlers.cache
                $body.files=@($objects)
                $body.urls=@(foreach ($file in $objects) {"$($selected.baseUrl.TrimEnd('/'))/$($file.path)"})
            } else {
                if (![IO.Directory]::Exists($folder)) {continue}
                $handler=$handlers.upload
                $body.directory=$folder
                $body.files=@($objects | Where-Object { $_.phase -ceq $phase })
                if ($machine) {$body.machine=$machine}
            }
            [IO.File]::WriteAllText($request,($body | ConvertTo-Json -Depth 8 -Compress))
            Invoke-BeBuildStep $phase $request $handler $selected.id
        }
    } finally { $stage.Delete($true) }
}

function Edit-Config {
    if ($Expected -cne $revision) {throw 'Configuration changed. Reload before saving.'}
    $group='sites'
    $old=$Site
    $rows=@($config[$group] | Where-Object { $_.id -cne $old })
    if ($old -and $old -cne '-' -and $rows.Count -eq $config[$group].Count) {throw 'Missing configuration'}
    if ($Action -eq 'Save') {
        $data=[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($Edit)) | ConvertFrom-Json -AsHashtable -DateKind String
        if ($data -isnot [Collections.IDictionary]) {throw 'Expected configuration row'}
        $rows+=$data
    }
    $config[$group]=$rows
    $validated=@(Read-Sites $config)
    $text=$config | ConvertTo-Json -Depth 8
    if ([Text.Encoding]::UTF8.GetByteCount($text) -gt 65536) {throw 'Oversized CDN configuration'}
    [void][IO.Directory]::CreateDirectory("$root/Editor")
    Assert-Physical "$root/Editor" $true
    $tmp="$root/Editor/.$([guid]::NewGuid()).tmp"
    try {
        [IO.File]::WriteAllText($tmp,$text)
        if ($revision -ne 'new' -and (Get-TextHash (Read-Data $path 65536)) -cne $revision) {throw 'Configuration changed'}
        [IO.File]::Move($tmp,$path,($revision -ne 'new'))
    } finally {[IO.File]::Delete($tmp)}
    return Get-TextHash $text
}

$root=[IO.Path]::TrimEndingDirectorySeparator($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Project))
Assert-Physical $root $true
$path="$root/Editor/cdn.json"
$config=[ordered]@{format='be.cdn/1';sites=@()}
$revision='new'
if ($Action -ne 'Local' -and [IO.File]::Exists($path)) {
    $raw=Read-Data $path 65536
    $revision=Get-TextHash $raw
    $config=$raw | ConvertFrom-Json -AsHashtable -DateKind String
}
$sites=@(Read-Sites $config)
if ($Action -in 'Save','Remove') {
    $revision=Edit-Config
    $sites=$config.sites
}
if ($Action -in 'List','Save','Remove') {
    [ordered]@{sites=$sites;revision=$revision} | ConvertTo-Json -Depth 6 -Compress
    return
}
$mode=if ($Action -eq 'Local') {'local'} else {'remote'}
$selected=$sites | Where-Object id -CEQ $Site
$handlers=[ordered]@{}
$machine=$null
if ($mode -ceq 'remote') {
    if (!$selected) {throw 'Select one configured CDN site'}
    if ($selected.adapter -ceq 'ssh') {$machine=Read-Machine}
    foreach ($phase in 'upload','cache') {
        if ($phase -eq 'cache' -and $selected.cache -ceq 'none') {continue}
        $name=if ($phase -eq 'cache') {$selected.cacheAdapter} else {$selected.adapter}
        $adapter=Get-Adapter $name ($phase -eq 'cache')
        Assert-Physical $adapter $false
        $handlers[$phase]=[ordered]@{path=$adapter;hash=(Get-FileHash -LiteralPath $adapter).Hash}
    }
}
$binding=Get-TextHash (@($selected,$handlers,$machine) | ConvertTo-Json -Depth 8 -Compress)
if ($TargetHash -and $TargetHash -cne $binding) {throw 'CDN target changed. Preview again.'}
if ($Action -eq 'Target') {
    [ordered]@{site=$selected;binding=$binding} | ConvertTo-Json -Depth 5 -Compress
    return
}
if ($Artifact -and ($Artifact -cnotmatch '\A(?:build|dist)(?:/[a-zA-Z0-9_-][a-zA-Z0-9_.-]*)+\z' -or
    $Artifact -match '(^|/)editor(/|$)|\.(?:/|$)')) {throw 'Expected a build/ or dist/ artifact'}
if ($mode -eq 'local' -and !$Artifact) {throw 'Local requires an artifact'}
$relative=if ($Artifact) {$Artifact} else {$selected.source}
$source=Join-Path $root $relative
$objects=[Collections.Generic.List[object]]::new()
if ($source -cmatch '\.(assetbundle|ab)\z') {
    $leaf=[IO.Path]::GetFileName($source)
    $source=[IO.Path]::GetDirectoryName($source)
    Add-ObjectFile $leaf 'assets'
} else {
    Assert-Physical $source $true
    if ([IO.File]::Exists("$source/manifest.json") -and [IO.File]::Exists("$source/bundle.txt")) {throw 'Ambiguous CDN roots'}
    if ([IO.File]::Exists("$source/bundle.txt")) {Add-Feed} else {Add-Remote}
}
$plan=[ordered]@{site=$selected;handlers=$handlers;machine=$machine;files=$objects}
$token=Get-TextHash ($plan | ConvertTo-Json -Depth 8 -Compress)
$send=$Action -eq 'Upload'
if ($Action -eq 'Upload' -and $Expected -cne $token) {throw 'Review the current plan before uploading'}
if ($send -or $mode -ceq 'local') {
    $target=if ($send) {"$($selected.remote)/$($selected.bucket)/$($selected.prefix)"} else {$root}
    $lock=[Threading.Mutex]::new($false,'be-cdn-'+(Get-TextHash $target))
    try {
        if (!$lock.WaitOne(0)) {throw 'An upload is already running for this destination'}
        try {
            if ($send) {Send-Release} else {Publish-BeLocalCdn}
        } finally {$lock.ReleaseMutex()}
    } finally {$lock.Dispose()}
}
$report=[ordered]@{site=$selected;count=$objects.Count;bytes=[long]($objects.size | Measure-Object -Sum).Sum
    token=$token;uploaded=$send;mode=$mode;output=$relative}
if (!$Summary) {$report.files=$objects}
else {$report.files=@($objects | Select-Object -First 8)}
$report | ConvertTo-Json -Depth 8 -Compress
