#requires -Version 7.5
param([switch]$CreateOnly)
$ErrorActionPreference='Stop'
$engine=Split-Path -Parent $PSScriptRoot
$cli="$PSScriptRoot/templates.ps1"
. "$engine/scripts/guard.ps1"
function Get-SourceSnapshot([string]$Path) {
    Get-ChildItem -LiteralPath $Path -Force -Recurse -File | Sort-Object FullName |
        ForEach-Object { "$($_.FullName) $((Get-FileHash -LiteralPath $_.FullName).Hash)" }
}
function Test-TemplateProject([string]$root,$row) {
    if (!$row.available) { throw "Missing or modified template: $($row.id)" }
    $before=Get-SourceSnapshot $row.source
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
    $game="$dir 实战"
    $gameMeta = & $cli -Action Create -Project $game -Id $row.id -ScenePreset gameplay | ConvertFrom-Json
    if ($gameMeta.gameplay -cne 'src/gameplay.wang' -or ![IO.File]::Exists("$game/src/gameplay.wang") -or
        ![IO.File]::Exists("$model/assets/models/orbit.glb")) { throw 'Missing preset files' }
    [IO.File]::AppendAllText("$game/src/main.wang","// local project edit")
    if (Compare-Object $before (Get-SourceSnapshot $row.source)) { throw 'Template source changed' }
    "PASS $($row.id) behavior, models, gameplay and isolated edits"
    if ($CreateOnly) { return }
    $plan=& "$PSScriptRoot/cook-graph.ps1" -Graph "$model/assets/game.graph.json" -Cache "$model/build/cooked"
    $official=& "$PSScriptRoot/cook-graph.ps1" -Graph "$engine/assets/models.graph.json" -Cache "$root/official"
    foreach ($id in 'arena','alternate') {
        if ($plan.Assets[$id].Digest -ne $official.Assets[$id].Digest) { throw "Different template mesh $id" }
    }
    foreach ($inputPath in $plan.Inputs.Keys) {
        if (![IO.Path]::IsPathFullyQualified($inputPath) -or ![IO.Path]::GetRelativePath($model,$inputPath).Replace('\','/').StartsWith('assets/')) { throw 'External template input' }
    }
    $actions = @('Check','Test')
    if (Test-BeHostPlatform 'windows') { $actions += 'Verify' }
    else { Write-Host "SKIP $($row.id) Verify: native demo player requires Windows x64 (host $(Get-BeHostPlatform))" }
    foreach ($action in $actions) {
        & $cli -Action $action -Project $dir
        if ($LASTEXITCODE) { throw "$action failed" }
    }
    if (Compare-Object $before (Get-SourceSnapshot $row.source)) { throw 'Template source changed' }
}
function Test-TemplateIntegrity([string]$root) {
    # Tamper only with a private fixture, without a repository or a compiler.
    $mirror="$root/fixture"
    [void][IO.Directory]::CreateDirectory("$mirror/tools")
    [void][IO.Directory]::CreateDirectory("$mirror/templates")
    $scriptPath="$mirror/tools/templates.ps1"
    [IO.File]::Copy($cli,$scriptPath)
    foreach ($entry in 'catalog.json','previews','sources') {
        Copy-Item -LiteralPath "$engine/templates/$entry" -Destination "$mirror/templates" -Recurse -Force
    }
    $source="$mirror/templates/sources/demo2d"
    $clean=& $scriptPath -Action List | ConvertFrom-Json
    if (!$clean[0].available -or !$clean[1].available) { throw 'Offline listing failed' }
    [IO.File]::AppendAllText("$source/src/main.wang","// modified")
    foreach ($change in 'source','manifest') {
        if ($change -eq 'manifest') {
            $manifest="$source.sha256"
            $digest=(Get-FileHash -LiteralPath "$source/src/main.wang").Hash
            [IO.File]::WriteAllText($manifest,([IO.File]::ReadAllText($manifest) -replace '[A-F0-9]{64}  src/main\.wang',"$digest  src/main.wang"))
        }
        $rows=& $scriptPath -Action List | ConvertFrom-Json
        if ($rows[0].available -or !$rows[1].available) { throw "Bad availability after modified $change" }
        try {
            & $scriptPath -Action Create -Id demo2d -Project "$root/invalid"
            throw "Accepted modified $change"
        } catch { if ($_.Exception.Message -notmatch 'Template integrity check failed') { throw } }
        if ([IO.Path]::Exists("$root/invalid") -or (Get-ChildItem -LiteralPath $root -Force -Filter '.be-create-*')) {
            throw 'Failed creation left output behind'
        }
    }
    'PASS rejected modified source and rewritten manifest'
}
$run=New-BeRunCache
try {
    $catalog = & $cli -Action List | ConvertFrom-Json
    if (@($catalog).Count -ne 2 -or ($catalog.id -join ',') -cne 'demo2d,demo3d') { throw 'Incomplete catalog' }
    foreach ($row in $catalog) { Test-TemplateProject $run.FullName $row }
    Test-TemplateIntegrity $run.FullName
} finally {
    Close-BeRunCache $run
}
