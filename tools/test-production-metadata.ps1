#requires -Version 7.7
# Boundary checks only. No compiler, SDK, installer, network or persisted key.
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/../scripts/guard.ps1"
. "$PSScriptRoot/export-staging.ps1"
$rejected=0
function Expect-Blocked([scriptblock]$Action) {
    try { $null=& $Action }
    catch {
        if ($_.Exception.Message -ne 'Editor production metadata cannot be a player input') { throw }
        $script:rejected++
        return
    }
    throw "Expected production metadata rejection in $Action"
}
function New-SourceStage([string]$Label) {
    $dir="$base/$Label"
    [void][IO.Directory]::CreateDirectory("$dir/src")
    $entry="$dir/src/player_geometry.wang"
    [IO.File]::WriteAllText($entry,'@version("1")')
    & "$PSScriptRoot/stage-game.ps1" -Project $project -Stage $dir -Entry $entry -GameplayOnly
    return $dir
}
$savedWang=$env:WANG_EXE
$run=New-BeRunCache
try {
    $base=$run.FullName
    $env:WANG_EXE="$base/never-start-wang.exe"
    $project="$base/Game"
    $null=& "$PSScriptRoot/templates.ps1" -Action Create -Id demo3d -Project $project -ScenePreset gameplay
    [void][IO.Directory]::CreateDirectory("$project/Editor")
    $ledger="$project/Editor/production.tsv"
    $private='private-'+[guid]::NewGuid().ToString('N').Substring(0,12)
    $task='task','t1','design','Alex','模型检查','2031-06-05','2031-06-06','todo','','assets/main.scene' -join [char]9
    $tag='asset','assets/main.scene',$private -join [char]9
    $body='BEPROD1',$task,$tag -join [char]10
    [IO.File]::WriteAllText($ledger,$body)
    $temp="$ledger.123.tmp"
    [IO.File]::WriteAllText($temp,'partial')
    $alias="$base/renamed.bin"
    [IO.File]::WriteAllText($alias,$body.Replace([string][char]10,[Environment]::NewLine),[Text.UTF8Encoding]::new($true))
    $staged=New-SourceStage 'clean'
    Assert-BePlayerTree $staged
    if (![IO.File]::Exists("$staged/src/project/gameplay.wang") -or [IO.Path]::Exists("$staged/Editor")) {
        throw 'Project source stage has unexpected contents'
    }
    foreach ($file in Get-ChildItem -LiteralPath $staged -File -Force -Recurse) {
        if ([IO.File]::ReadAllText($file.FullName).Contains($private)) { throw 'Private tag in source stage' }
    }
    [IO.File]::Copy($ledger,"$project/src/alias.wang")
    Expect-Blocked { New-SourceStage 'bad' }
    [IO.File]::Delete("$project/src/alias.wang")
    Expect-Blocked { Assert-BePlayerInput "$project/EDITOR/PRODUCTION.TSV" }
    Expect-Blocked { Assert-BePlayerInput $temp }
    Expect-Blocked { Assert-BePlayerInput $alias }
    [void][IO.Directory]::CreateDirectory("$staged/nested/Editor")
    [IO.File]::Copy($temp,"$staged/nested/Editor/production.tsv.123.tmp")
    Expect-Blocked { Assert-BePlayerTree $staged }

    # Check the real project graph, including assets outside the default group.
    $graph="$project/assets/game.graph.json"
    $plan=& "$PSScriptRoot/project-graph.ps1" -Project $project
    if (!$plan.Selected.scene -or !$plan.Selected.texture) { throw 'Missing valid project assets' }
    $original=[IO.File]::ReadAllText($graph)
    $extra="$project/assets/alias.json"
    $null=New-Item -ItemType HardLink -Path $extra -Target $ledger
    try {
        [IO.File]::WriteAllText($graph,$original.Replace('night.scene.json','alias.json'))
        Expect-Blocked { & "$PSScriptRoot/project-graph.ps1" -Project $project }
    } finally {
        [IO.File]::Delete($extra)
        [IO.File]::WriteAllText($graph,$original)
    }
    # First sorted leaf is a layered texture. Reject the dependency before
    # discovering the importer or calculating a cook key.
    [IO.File]::Copy($ledger,"$project/assets/tile.png")
    [IO.File]::WriteAllText("$project/assets/layers.json",'{"format":"be.layers/1","layers":[{"id":1,"source":"tile.png"},{"id":2,"source":"tile.png"}]}')
    $fixture="$project/assets/check.graph.json"
    [IO.File]::WriteAllText($fixture,'{"format":"blackengine.graph/1","default":"main","assets":{"a":{"texture":"layers.json"},"b":{"scene":"main.scene"},"c":{"rgb":"abc123"}},"packages":{"main":["a","b","c"]}}')
    Expect-Blocked { & "$PSScriptRoot/cook-graph.ps1" -Graph $fixture -Cache "$base/cache" }

    foreach ($target in 'windows','android','ios','web') {
        Expect-Blocked { & "$PSScriptRoot/player.ps1" $target -Texture $ledger -OutDir "$base/out" }
    }
    foreach ($tool in 'windows/build','pack-apk.wang','pack-ios','pack-web') {
        Expect-Blocked { & "$PSScriptRoot/$tool.ps1" -BaseAudio $alias }
    }
    Expect-Blocked { & "$PSScriptRoot/pack-apk.wang.ps1" -BaseTexture $temp -AppBundle }
    Expect-Blocked {
        Invoke-LocalExport $project web {
            [IO.File]::Copy($ledger,"$stage/base.betex")
            '{}'
        }
    }
    if (@(Get-ChildItem -LiteralPath "$project/build" -Force).Count) { throw 'Rejected stage left output' }
    $key=[Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
    try {
        $feed="$base/feed"
        $null=& "$PSScriptRoot/publish-player.ps1" -Signer $key -Version 1 -Rgb abc123 -OutDir $feed
        $hash=(Get-FileHash -LiteralPath "$feed/manifest.txt").Hash
        Expect-Blocked { & "$PSScriptRoot/publish-player.ps1" -Signer $key -Version 2 -Audio $ledger -OutDir $feed }
        Expect-Blocked { & "$PSScriptRoot/publish-bundle.ps1" -Signer $key -Version 2 -Rgb abc123 -Mesh $alias -Texture $ledger -OutDir $feed }
        if ((Get-FileHash -LiteralPath "$feed/manifest.txt").Hash -cne $hash -or
            @(Get-ChildItem -LiteralPath $feed -Filter '*.bechunk' -Force).Count) { throw 'Rejected release changed the feed' }
    } finally { $key.Dispose() }
    if ([IO.File]::ReadAllText($ledger) -cne $body) { throw 'Editor data changed' }
    "PASS production metadata boundary: $rejected rejected, valid project and RGB publication retained"
} finally {
    $env:WANG_EXE=$savedWang
    Close-BeRunCache $run
}
