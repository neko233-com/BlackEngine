#requires -Version 7.7
# Disposable player, library, audit and AB inputs. No SDK or project code.
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/../scripts/guard.ps1"
. "$PSScriptRoot/player-boundary.ps1"
function Assert-EditorOnly([scriptblock]$Check) {
    try {$null=& $Check}
    catch {
        if ($_.Exception.Message -notmatch '^Editor-only') {throw}
        return
    }
    throw "Expected editor-only rejection: $Check"
}
$run=New-BeRunCache
try {
    $base=$run.FullName
    $project="$base/Game"
    foreach ($dir in 'PM/concepts','assets/ui/_drafts/sub','assets/hd/mini','audit/us','src') {
        [void][IO.Directory]::CreateDirectory("$project/$dir")
    }
    [IO.File]::WriteAllText("$project/blackengine.project.json",'{"format":"blackengine.project/1"}')
    foreach ($file in 'assets/ui/_drafts/sub/page.png','assets/ui/_sample.png','assets/ui/hud_small.png',
        'assets/ui/hud_small_audit.png','PM/concepts/page.png','assets/hd/mini/0.png','assets/hd/mini/_ref.png') {
        [IO.File]::WriteAllText("$project/$file",$file)
    }
    if (!(Test-BeEditorPath 'pM\illustration.png') -or !(Test-BeEditorPath 'assets\UI\_design\page.png') -or
        (Test-BeEditorPath 'assets/ui/hud_small.png') -or (Test-BeEditorPath 'src/_Module.wang')) {throw 'Incorrect reserved path rules'}
    Assert-BePlayerInput "$project/assets/ui/hud_small.png"
    Assert-EditorOnly {Assert-BePlayerInput "$project/PM/concepts/page.png"}
    Assert-EditorOnly {Assert-BePlayerInput "$project/assets/ui/_sample.png"}
    Assert-EditorOnly {Assert-BePlayerInput "$project/assets/ui/_drafts/sub/page.png" $project}
    $graph="$project/assets/game.graph.json"
    [IO.File]::WriteAllText($graph,'{"format":"blackengine.graph/1","default":"main","assets":{"a":{"texture":"ui/_sample.png"}},"packages":{"main":["a"]}}')
    Assert-EditorOnly {& "$PSScriptRoot/read-graph.ps1" -Graph $graph}
    $manifest="$project/assets/hd/mini/manifest.json"
    [IO.File]::WriteAllText($manifest,'{"format":"be.hdmini/1","width":16,"height":16,"layers":1,"files":["0.png"]}')
    Copy-BePlayerHdLayers $project "$base/hd"
    if ((Get-ChildItem "$base/hd" -File).Count -ne 2 -or ![IO.File]::Exists("$base/hd/0.png")) {throw 'Unexpected HD staging'}
    [IO.File]::WriteAllText($manifest,'{"layers":1,"files":["_ref.png"]}')
    Assert-EditorOnly {Copy-BePlayerHdLayers $project "$base/rejected-hd"}
    [void][IO.Directory]::CreateDirectory("$base/stage/assets/ui/_drafts")
    Assert-EditorOnly {Assert-BePlayerTree "$base/stage"}
    [IO.File]::WriteAllText("$project/audit/us/review.json",'{"format":"blackengine.audit/1","enabled":true,"folders":["assets/ui"]}')
    $audit=& "$PSScriptRoot/asset-audit.ps1" -Action check -Project $project -Profile us/review | ConvertFrom-Json
    if ($audit.count -ne 1 -or $audit.assets[0].original -cne 'assets/ui/hud_small.png') {throw 'Audit included editor references'}

    [IO.File]::WriteAllText("$project/wang.toml","[package]`n"+'name = "gallery"'+"`n"+'version = "1.0.0"')
    [IO.File]::WriteAllText("$project/wang.assets.json",'{"format":"wang.assets/1","groups":["hud"]}')
    $guid='1234567890ab4cde8f1234567890abcd'
    [IO.File]::WriteAllText("$project/assets/ui/_sample.png.meta",('{"format":"be.asset/1","guid":"'+$guid+'"}'))
    $hash=(Get-FileHash "$project/assets/ui/hud_small.png").Hash.ToLowerInvariant()
    $rows=@(@{id='live';file='ui/hud_small.png';sha256=$hash},
        @{id='draft';file="guid:$guid";sha256=('1'*64)},@{id='sketch';file='ui/_drafts/sub/page.png';sha256=('2'*64)})
    [IO.File]::WriteAllText("$project/assets/hud.catalog.json",($rows|ConvertTo-Json -Compress))
    $lib=& "$PSScriptRoot/asset-library.ps1" -Action import -Package $project -Project $project -Group hud | ConvertFrom-Json
    $size=([IO.FileInfo]"$project/assets/ui/hud_small.png").Length
    if ($lib.bytes -ne $size -or $lib.entries -ne 1 -or $lib.copied -ne 1 -or
        [IO.File]::ReadAllText("$project/$($lib.index)") -match 'draft|sketch') {throw 'Library included reference bytes'}

    [IO.File]::WriteAllBytes("$base/key",[Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
    $bundle="$base/game.assetbundle"
    $null=& node "$PSScriptRoot/assetbundle.mjs" pack $project $bundle "$base/key"
    if ($LASTEXITCODE) {throw 'AB packing failed'}
    $listing=& node "$PSScriptRoot/assetbundle.mjs" list $bundle "$base/key" | ConvertFrom-Json
    if ($LASTEXITCODE -or $listing.files.id -cnotcontains 'assets/ui/hud_small.png' -or
        @($listing.files.id -match '(?:^|/)(?:PM/|_)').Count) {throw 'Unexpected AB contents'}
    $null=& node "$PSScriptRoot/assetbundle.mjs" pack "$project/assets/ui/_drafts/sub" "$base/rejected.assetbundle" "$base/key" 2>&1
    if (!$LASTEXITCODE -or [IO.File]::Exists("$base/rejected.assetbundle")) {throw 'Packed a reserved AB root'}
    'PASS PM and reference path guards, graph inputs, HD staging, audit, library counts and AB contents'
} finally {Close-BeRunCache $run}
