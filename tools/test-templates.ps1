#requires -Version 7.5
$ErrorActionPreference='Stop'
$engine=Split-Path -Parent $PSScriptRoot
$cli="$PSScriptRoot/templates.ps1"
$root=[IO.Directory]::CreateDirectory("$engine/build/templates-$([guid]::NewGuid().ToString('N'))").FullName
$catalog = & $cli -Action List | ConvertFrom-Json
if (@($catalog).Count -ne 2 -or ($catalog.id -join ',') -cne 'demo2d,demo3d') { throw 'Incomplete catalog' }
foreach ($row in $catalog) {
    if (!$row.available) { throw "Missing gitlink: $($row.id)" }
    $before=git -C $row.source status --porcelain
    if ($LASTEXITCODE) { throw 'Cannot inspect source' }
    $dir="$root/示例 $($row.id)"
    $meta=& $cli -Action Create -Project $dir -Id $row.id | ConvertFrom-Json
    if ($meta.revision -cne $row.revision -or $meta.template -cne $row.id) { throw 'Revision mismatch' }
    foreach ($file in '.git','.gitmodules','build','dist') {
        if (Test-Path -LiteralPath "$dir/$file") { throw "Unexpected output: $file" }
    }
    foreach ($file in 'src/main.wang','AGENTS.md','assets/icon.svg','assets/devices.json','assets/preview.png','game.settings.json','player.settings.json') {
        if (!(Test-Path -LiteralPath "$dir/$file" -PathType Leaf)) { throw "Missing $file" }
    }
    $settings=Get-Content -Raw -LiteralPath "$dir/game.settings.json" | ConvertFrom-Json
    if ($settings.width -ne 1920 -or $settings.height -ne 1080) { throw 'Wrong default dimensions' }
    $rejected=$false
    try { & $cli -Action Create -Project $dir -Id $row.id } catch {
        if ($_.Exception.Message -notmatch 'already exists') { throw }
        $rejected=$true
    }
    if (!$rejected) { throw 'Refused overwrite expected' }
    $model="$dir 模型"
    $modelMeta = & $cli -Action Create -Project $model -Id $row.id -ScenePreset models | ConvertFrom-Json
    if ($modelMeta.name -cne (Split-Path -Leaf $model) -or (Get-Content -LiteralPath "$model/game.settings.json" -Raw | ConvertFrom-Json).title -cne $modelMeta.name) { throw 'Project name mismatch' }
    $plan=& "$PSScriptRoot/cook-graph.ps1" -Graph "$model/assets/game.graph.json" -Cache "$model/build/cooked"
    $official=& "$PSScriptRoot/cook-graph.ps1" -Graph "$engine/assets/models.graph.json" -Cache "$root/official"
    foreach ($id in 'arena','alternate') {
        if ($plan.Assets[$id].Digest -ne $official.Assets[$id].Digest) { throw "Different template mesh $id" }
    }
    foreach ($inputPath in $plan.Inputs.Keys) {
        if (![IO.Path]::IsPathFullyQualified($inputPath) -or ![IO.Path]::GetRelativePath($model,$inputPath).Replace('\','/').StartsWith('assets/')) { throw 'External template input' }
    }
    foreach ($action in 'Check','Test','Verify') {
        & $cli -Action $action -Project $dir
        if ($LASTEXITCODE) { throw "$action failed" }
    }
    $after=git -C $row.source status --porcelain
    if ($LASTEXITCODE -or (Compare-Object @($before | Out-String) @($after | Out-String))) { throw 'Demo checkout changed' }
}
"PASS: both official templates in $root"
