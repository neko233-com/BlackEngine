#requires -Version 7.7
# No cloud access. Optionally exercise the real rclone binary against local aliases.
param([string]$Rclone)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$tool="$PSScriptRoot/../tools/cdn-upload.ps1"
$work=[IO.Directory]::CreateDirectory("$PSScriptRoot/../build/cdn-$([guid]::NewGuid())").FullName
$project="$work/QA project"
$config="$project/Editor/cdn.json"
$remote="$project/.local-cdn-server"
$feed="$project/build/feed"
$prior=@{}
foreach ($name in 'BLACKENGINE_CDN_ADAPTERS','BE_CDN_TEST_LOG','BLACKENGINE_RCLONE','RCLONE_CONFIG') {
    $prior[$name]=[Environment]::GetEnvironmentVariable($name)
}
function Check($ok,$message) {if (!$ok) {throw $message}}
function Reject([scriptblock]$Code,[string]$Pattern) {
    try {& $Code | Out-Null} catch {
        if ($_.Exception.Message -notmatch $Pattern) {throw}
        return
    }
    throw "Expected failure: $Pattern"
}
function Save { [IO.File]::WriteAllText($config,($data | ConvertTo-Json -Depth 6)) }
function Plan([string]$Id) {& $tool -Project $project -Action Plan -Site $Id | ConvertFrom-Json}
function Publish($review) {& $tool -Project $project -Action Upload -Site $review.site.id -Expected $review.token | ConvertFrom-Json}
function Digest([string]$File) {(Get-FileHash -LiteralPath $File).Hash.ToLowerInvariant()}
try {
    foreach ($path in "$remote/bundles","$project/Editor",$feed,"$work/adapters") {[void][IO.Directory]::CreateDirectory($path)}
    $env:BLACKENGINE_CDN_ADAPTERS="$work/adapters"
    $env:BE_CDN_TEST_LOG="$work/log"
    $example="$PSScriptRoot/../examples/cdn/cdn.json"
    $data=Get-Content -LiteralPath $example -Raw | ConvertFrom-Json -AsHashtable
    Save
    $list=& $tool -Project $project | ConvertFrom-Json
    Check ($list.sites.Count -eq 5) 'Missing cloud presets'
    $ab="$remote/bundles/main.assetbundle"
    [IO.File]::WriteAllText($ab,'BEAB')
    [IO.File]::WriteAllText("$remote/bundles/old.assetbundle",'stale')
    [IO.File]::WriteAllText("$remote/.server.json",'local')
    [IO.File]::WriteAllText("$remote/signing.key",'private')
    $row=@{name='main';path='bundles/main.assetbundle';sha256=(Digest $ab);size=4;files=@('atlas.bin')}
    $manifest=@{format='be.remote-manifest/1';version=('a'*64);files=@{'atlas.bin'=@{size=1;sha256=('b'*64)}};bundles=@($row)}
    [IO.File]::WriteAllText("$remote/manifest.json",($manifest | ConvertTo-Json -Depth 6))
    Copy-Item -LiteralPath $ab -Destination "$project/build/level.assetbundle"
    $chunk=Digest $ab
    Copy-Item -LiteralPath $ab -Destination "$feed/$chunk.bechunk"
    [IO.File]::WriteAllText("$feed/temp","BPK2:10000:main`nA:sky:BE2:4:$chunk`nA:ground:BE2:4:$chunk`nP:main:sky,ground")
    $cat=Digest "$feed/temp"
    Move-Item -LiteralPath "$feed/temp" -Destination "$feed/$cat.becat"
    [IO.File]::WriteAllText("$feed/bundle.txt","BE4:1:${cat}:$([Convert]::ToBase64String([byte[]]::new(64)))")
    $reviews=@(foreach ($s in $data.sites) {Plan $s.id})
    Check (($reviews.count -eq 5) -and ($reviews[0].files.path -join ',') -ceq 'bundles/main.assetbundle,manifest.json') 'AB allowlist'
    Check (($reviews[3].files.phase -join ',') -ceq 'assets,catalog,release') 'BE4 order / chunk deduplication'
    Check ($reviews[4].count -eq 1 -and $reviews[4].bytes -eq 4) 'Single archive'
    Check ($reviews[0].token -cne $reviews[1].token) 'Different destinations'
    $first=$data.sites[0]
    $first.adapter='ossfix'
    Save
    $custom="$work/adapters/ossfix.ps1"
    [IO.File]::WriteAllText($custom,@'
param($Request)
$ErrorActionPreference='Stop'
$batch=Get-Content -LiteralPath $Request -Raw | ConvertFrom-Json
if ($batch.format -ne 'be.cdn-upload/1' -or !$batch.files.Count) {exit 9}
foreach ($file in $batch.files) {
    if ((Get-FileHash -LiteralPath (Join-Path $batch.directory $file.path)).Hash -ne $file.sha256) {exit 8}
}
Add-Content -LiteralPath $env:BE_CDN_TEST_LOG -Value $batch.phase
Write-Output 'ADAPTER_OUTPUT_MUST_STAY_PRIVATE'
if ($batch.site.remote -eq 'fail') {exit 17}
'@)
    $review=Plan 'cn-test'
    Reject {Publish $reviews[0]} 'Review'
    Reject {& $tool -Project $project -Action Upload -Site cn-test} 'Review'
    Check (![IO.File]::Exists($env:BE_CDN_TEST_LOG)) 'Preview or stale plan invoked adapter'
    $outcome=Publish $review
    Check ($outcome.uploaded -and ((Get-Content $env:BE_CDN_TEST_LOG) -join ',') -ceq 'assets,release') 'Override order'
    Add-Content $custom '# patched'
    Reject {Publish $review} 'Review'
    $first.remote='fail';Save
    Reject {Publish (Plan 'cn-test')} 'assets .*17'
    Check (((Get-Content $env:BE_CDN_TEST_LOG) -join ',') -ceq 'assets,release,assets') 'Published manifest after failure'
    $first.source='../private';Save
    Reject {Plan 'cn-test'} 'Invalid destination'
    $first.source='.local-cdn-server';$first.secret='forbidden';Save
    Reject {Plan 'cn-test'} 'Unknown CDN field'
    $first.Remove('secret');$first.id='us';Save
    Reject {Plan 'us'} 'duplicate'
    $data=Get-Content -LiteralPath $example -Raw | ConvertFrom-Json -AsHashtable
    Save
    if ($Rclone) {
        $env:BLACKENGINE_RCLONE=(Get-Item -LiteralPath $Rclone).FullName
        $env:RCLONE_CONFIG="$work/rclone.conf"
        foreach ($s in $data.sites) {
            Add-Content -LiteralPath $env:RCLONE_CONFIG -Value @("[$($s.remote)]","type = alias","remote = $work/local")
        }
        foreach ($review in $reviews) {
            $site=$review.site
            Check (Publish $review).uploaded "Local rclone failed for $($site.provider)"
            $dir="$work/local/$($site.bucket)/$($site.prefix)"
            foreach ($file in $review.files) {Check ((Digest "$dir/$($file.path)") -ceq $file.sha256) 'Local object mismatch'}
            Check (@(Get-ChildItem $dir -Recurse -File -Force).Count -eq $review.count) 'Unexpected extra files'
        }
        'PASS rclone local aliases (5 providers)'
    }
    [IO.File]::WriteAllText($ab,'BADD')
    Reject {Plan 'cn-test'} 'SHA-256'
    [IO.File]::Delete($ab)
    [void](New-Item -ItemType HardLink -Path $ab -Target "$project/build/level.assetbundle")
    Reject {Plan 'cn-test'} 'unlinked'
    [IO.File]::Delete($ab)
    [IO.File]::WriteAllText("$project/build/level.assetbundle",'new!')
    Reject {Publish $reviews[4]} 'Review'
    'PASS sites, AB + BE4 plans, overrides, stale plans, failure ordering, unsafe inputs'
} finally {
    foreach ($name in $prior.Keys) {[Environment]::SetEnvironmentVariable($name,$prior[$name])}
    [IO.Directory]::Delete($work,$true)
}
