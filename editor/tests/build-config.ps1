#requires -Version 7.7
# Exercise isolated first/hot pipelines, real BAB1 packing, local staging,
# explicit site references and trusted external nodes without cloud accounts.
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$work=[IO.Directory]::CreateDirectory("$PSScriptRoot/../build/pipeline-$([guid]::NewGuid())").FullName
$project="$work/game"
$tool="$PSScriptRoot/../tools/build-config.ps1"
$cdn="$PSScriptRoot/../tools/cdn-upload.ps1"
$prior=@{}
foreach ($key in 'BLACKENGINE_AB_KEY','BLACKENGINE_BUILD_NODES','BLACKENGINE_CDN_ADAPTERS','BLACKENGINE_CDN_MACHINES','BE_QA_LOG') {
    $prior[$key]=[Environment]::GetEnvironmentVariable($key)
}
function Check($ok,$reason) {if (!$ok) {throw $reason}}
function Reject([scriptblock]$Run,$pattern) {
    try {& $Run | Out-Null} catch {if ($_.Exception.Message -notmatch $pattern) {throw};return}
    throw "Expected rejection: $pattern"
}
function Encode($row) {[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes(($row | ConvertTo-Json -Depth 7 -Compress)))}
function Save($config,[string]$version='new') {
    $r=& $tool -Action Save -Project $project -Name $config.id -Expected $version -Edit (Encode $config) | ConvertFrom-Json
    return ($r.assets | Where-Object id -CEQ $config.id).revision
}
function Build([string]$id) {
    $plan=& $tool -Action Plan -Project $project -Name $id | ConvertFrom-Json
    & $tool -Action Build -Project $project -Name $id -Expected $plan.token | ConvertFrom-Json
}
try {
    [void][IO.Directory]::CreateDirectory("$project/build/cooked")
    $env:BLACKENGINE_BUILD_NODES=$env:BLACKENGINE_CDN_ADAPTERS=$env:BLACKENGINE_CDN_MACHINES=$work
    $env:BE_QA_LOG="$work/steps"
    [IO.File]::WriteAllText("$work/record.ps1",@'
param($Request)
$ErrorActionPreference='Stop'
$step=Get-Content -LiteralPath $Request -Raw | ConvertFrom-Json
if ($step.format -eq 'be.build-node/1') {
    if ($step.lane -eq 'hot' -and !$step.artifact) {exit 6}
    Add-Content $env:BE_QA_LOG $step.lane
} else {
    Add-Content $env:BE_QA_LOG $step.phase
    if ($step.phase -in 'refresh','preheat') {
        if ($step.urls.Count -ne 1 -or $step.urls[0] -ne 'https://example.com/game/full.assetbundle') {exit 5}
        if ($step.site.remote -eq 'fail') {exit 7}
    }
}
'@)
    $env:BLACKENGINE_AB_KEY="$work/ab.key"
    [IO.File]::WriteAllBytes($env:BLACKENGINE_AB_KEY,[Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
    [IO.File]::WriteAllText("$project/build/cooked/atlas.bin",'test-asset')
    [void][IO.Directory]::CreateDirectory("$project/build/cooked/_notes")
    [IO.File]::WriteAllText("$project/build/cooked/_notes/art.png",'draft')
    [IO.File]::WriteAllText("$project/build/cooked/_layout.png",'reference')
    $archive=@{kind='archive';value='build/cooked'}
    $log=@{kind='extension';value='record'}
    $local=@{kind='local';value=''}
    $upload=@{kind='cdn';value='qa'}
    $row=[ordered]@{format='be.build-config/1';id='full';scope='first';first=@($log);hot=@($archive,$log,$local,$upload)}
    $r=Save $row
    Reject {Save $row 'bad'} 'changed'
    Reject {& $tool -Action Plan -Project $project -Name full -BuildLane hot} 'does not enable'
    $first=Build full
    Check ($first.results.Count -eq 1 -and (Get-Content $env:BE_QA_LOG -Raw).Trim() -eq 'first') 'First executed hot steps'
    $row.scope='hot';$row.hot=@($archive)
    $r=Save $row $r
    $offline=Build full
    $file="$project/$($offline.results[0].output)"
    Check ([IO.File]::Exists($file) -and ![IO.Directory]::Exists("$project/.local-cdn-server")) 'Offline archive touched CDN'
    $index=& node "$PSScriptRoot/../../tools/assetbundle.mjs" list $file $env:BLACKENGINE_AB_KEY
    Check (!$LASTEXITCODE -and "$index" -match 'atlas.bin' -and "$index" -notmatch '_layout|_notes|art.png') 'Invalid BAB1 contents'
    $row.hot=@($archive,$local)
    $r=Save $row $r
    $staged=Build full
    $path="$project/.local-cdn-server/full.assetbundle"
    Check ((Get-FileHash $path).Hash -eq (Get-FileHash "$project/$($staged.results[0].output)").Hash) 'Local artifact mismatch'
    $row.hot=@($upload,$archive)
    Reject {Save $row $r} 'preceding'
    $row.first=@($archive)
    Reject {Save $row $r} 'hot-update'
    $row.first=@($log);$row.scope='all';$row.hot=@($archive,$log,$local,$upload)
    $r=Save $row $r
    Reject {Build full} 'configured CDN'
    $firstOnly=& $tool -Action Plan -Project $project -Name full -BuildLane first | ConvertFrom-Json
    Check ($firstOnly.steps.Count -eq 1 -and $firstOnly.steps[0].lane -ceq 'first') 'First tab resolved a hot dependency'
    $one=& $tool -Action Build -Project $project -Name full -BuildLane first -Expected $firstOnly.token | ConvertFrom-Json
    Check ($one.scope -ceq 'first' -and $one.results.Count -eq 1) 'Scoped run did not select one lane'
    $site=@{id='qa';provider='aliyun';adapter='record';remote='oss';bucket='ab-qa';prefix='game';baseUrl='https://example.com/game';source='build/feed';cache='both';cacheAdapter='record'}
    $saved=& $cdn -Project $project -Action Save -Expected new -Edit (Encode $site) | ConvertFrom-Json
    $hotOnly=& $tool -Action Plan -Project $project -Name full -BuildLane hot | ConvertFrom-Json
    Check ($hotOnly.steps.Count -eq 4 -and $hotOnly.steps[0].lane -ceq 'hot') 'Bad hot preview'
    Reject {& $tool -Action Build -Project $project -Name full -BuildLane hot -Expected $firstOnly.token} 'Preview again'
    Reject {& $tool -Action Build -Project $project -Name full -Expected $firstOnly.token} 'Preview again'
    $result=Build full
    Check ($result.results.Count -eq 5) 'Incomplete build'
    Check (((Get-Content $env:BE_QA_LOG) -join ',') -eq 'first,first,first,hot,assets,refresh,preheat') 'Wrong node or cache order'
    $old=& $tool -Action Plan -Project $project -Name full | ConvertFrom-Json
    $site.remote='fail'
    $saved=& $cdn -Project $project -Action Save -Expected $saved.revision -Site qa -Edit (Encode $site) | ConvertFrom-Json
    Reject {& $tool -Action Build -Project $project -Name full -Expected $old.token} 'changed'
    Reject {Build full} 'refresh .*7'
    Check ((Get-Content $env:BE_QA_LOG -Tail 1) -eq 'refresh') 'Preheat ran after refresh failure'
    $site.provider='ssh';$site.adapter='ssh';$site.remote='qa-ssh';$site.cache='none'
    $saved=& $cdn -Project $project -Action Save -Expected $saved.revision -Site qa -Edit (Encode $site) | ConvertFrom-Json
    [IO.File]::WriteAllText("$work/known_hosts",'fixture')
    @{host='example.com';user='qa';root='/srv';knownHosts="$work/known_hosts"} | ConvertTo-Json | Set-Content "$work/qa-ssh.json"
    $target=& $cdn -Project $project -Action Target -Site qa | ConvertFrom-Json
    Check ($target.site.auth -eq 'password,key') 'Default SSH fallback'
    $null=& $tool -Action Remove -Project $project -Name full -Expected $r
    Check (![IO.File]::Exists("$project/Editor/BuildConfigs/full.json")) 'Remove failed'
    # The hot packer must work without a gameplay script, scene or IDE folder.
    $stage=[IO.Directory]::CreateDirectory("$work/stage").FullName
    $texture=[byte[]]::new(12+512*512*4)
    [Text.Encoding]::ASCII.GetBytes('BTX1').CopyTo($texture,0)
    [BitConverter]::GetBytes(512).CopyTo($texture,4)
    [BitConverter]::GetBytes(512).CopyTo($texture,8)
    [IO.File]::WriteAllBytes("$stage/atlas.betex",$texture)
    foreach ($platform in 'wechat','douyin') {
        $out=[IO.Directory]::CreateDirectory("$work/$platform").FullName
        $backend=if ($platform -eq 'wechat') {'auto'} else {'webgpu'}
        @{platform=$platform;backend=$backend;width=1920;height=1080;title='QA';post=$null
            remote=@{baseUrl='https://example.com/ab';bundle=$true}} | ConvertTo-Json | Set-Content "$stage/export.json"
        $null=& node "$PSScriptRoot/../../minigame/package.mjs" --assets-only $stage $out
        Check (!$LASTEXITCODE -and [IO.File]::Exists("$out/remote/bundles/remote_bundle.assetbundle") -and
            [IO.File]::Exists("$out/remote/manifest.json") -and @(Get-ChildItem $out -Recurse -File).Count -eq 2) "Hot update isolation: $platform"
    }
    'PASS independent pipelines, real BAB1, local, remote, cache ordering, SSH profile, stale revisions'
} finally {
    foreach ($name in $prior.Keys) {[Environment]::SetEnvironmentVariable($name,$prior[$name])}
    [IO.Directory]::Delete($work,$true)
}
