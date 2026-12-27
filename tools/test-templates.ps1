#requires -Version 7.5
[CmdletBinding(DefaultParameterSetName='Templates')]
param(
    [Parameter(ParameterSetName='Templates')][switch]$CreateOnly,
    [Parameter(Mandatory,ParameterSetName='Installed')][switch]$Installed,
    [Parameter(ParameterSetName='Installed')][switch]$Gameplay,
    [Parameter(ParameterSetName='Installed')][Alias('Engine')][ValidateNotNullOrEmpty()][string]$StagedRoot,
    [Parameter(Mandatory,ParameterSetName='ModulePlayer')][ValidateSet('demo2d','demo3d')][string]$ModulePlayer,
    [Parameter(ParameterSetName='ModulePlayer')][switch]$WithPackages
)
$ErrorActionPreference='Stop'
$engine=Split-Path -Parent $PSScriptRoot
$cli="$PSScriptRoot/templates.ps1"
. "$engine/scripts/guard.ps1"
if ($Installed) {
    # Exercise the same staged scripts as a real install, with no user projects
    # or inherited development toolchain. -Engine accepts a trusted staged root.
    . "$engine/scripts/desktop-distribution.ps1"
    $old=@($env:PATH,$env:WANG_EXE,$env:WANG_HOME,$env:WANG_AOT_SRC,$env:BLACKENGINE_BUNDLE,
        $env:BLACKENGINE_MIRROR,$env:BLACKENGINE_OFFLINE,$env:BLACKENGINE_RUNTIME_ROOT)
    $run=New-BeRunCache
    try {
        $base=$run.FullName
        if ($StagedRoot) {
            $root=(Get-Item -LiteralPath $StagedRoot).FullName
        } else {
            $root="$base/安装 Engine"
            $plan=Get-BeDesktopPlan -Profile Core
            Copy-BeDesktopInputs $plan $engine $root
            $null=& "$PSScriptRoot/bootstrap.ps1" -Action Stage -Root "$root/$($plan.bundle)" -Wang (Get-Wang)
        }
        $target="$root/tools/templates.ps1"
        if (![IO.File]::Exists("$root/bootstrap/$(Get-BeBootstrapTarget)/runtime.json")) { throw 'Expected a staged engine for this host' }
        $env:PATH=[IO.Directory]::CreateDirectory("$base/no tools").FullName
        $env:WANG_EXE="$base/missing-wang"
        $env:WANG_AOT_SRC=$env:PATH
        $env:WANG_HOME=$null
        $env:BLACKENGINE_BUNDLE=$null
        $env:BLACKENGINE_MIRROR=$null
        $env:BLACKENGINE_OFFLINE='1'
        $env:BLACKENGINE_RUNTIME_ROOT="$base/私有 runtime"
        $catalog=& $target -Action List | ConvertFrom-Json
        if (($catalog.id -join ',') -cne 'demo2d,demo3d' -or $catalog.available -contains $false) { throw 'Invalid installed catalog' }
        $rejected=0
        $checks=0
        $opts=if ($Gameplay) { @{ScenePreset='gameplay'} } else { @{} }
        $errors=[Collections.Generic.List[string]]::new()
        foreach ($id in 'demo2d','demo3d') {
            $expected=if (!$Gameplay) {'software'} elseif ($id -eq 'demo2d') {'sprites'} else {'actors'}
            $path="$base/小队 $id"
            $null=& $target -Action Create -Id $id -Project $path @opts
            $info=& $target -Action Info -Project $path | ConvertFrom-Json
            if ($info.presentation -cne $expected -or $info.template -cne $id -or [IO.Path]::Exists("$path/tests")) { throw "Incorrect installed project $id" }
            # Reject before resolving Wang. Even an older package must never
            # accidentally start a player or a native build in this test.
            $env:BLACKENGINE_BUNDLE="$base/unavailable"
            $actions=@('Test','Replay')
            if ($expected -eq 'software' -or !$IsWindows -or ![IO.File]::Exists("$root/tools/windows/preview.ps1")) { $actions+=@('Build','Play','Verify') }
            foreach ($action in $actions) {
                try { $null=& $target -Project $path -Action $action }
                catch {
                    if ($_.Exception.Message -notlike "Desktop template $action unavailable*") { throw "Unexpected $action failure for $id : $_" }
                    if ([IO.Path]::Exists("$path/build")) { throw "$action created build for $id" }
                    $rejected++
                    continue
                }
                throw "Unexpected $action success for $id"
            }
            $env:BLACKENGINE_BUNDLE=$null
            if ([IO.File]::ReadAllText("$path/AGENTS.md") -cne [IO.File]::ReadAllText("$root/templates/PROJECT-DESKTOP-AGENTS.md")) { throw "Wrong guide for $id" }
            $result=[Collections.Generic.List[string]]::new()
            try { & $target -Project $path -Action Check | ForEach-Object { $result.Add($_) } }
            catch {
                $errors.Add("Check failed for $id : $_"+[Environment]::NewLine+($result -join [Environment]::NewLine))
                continue
            }
            $count=if ($expected -eq 'software') {1} else {2}
            if (@($result -match '^ok:').Count -ne $count -or [IO.Path]::Exists("$path/build")) { throw "Check failed for $id : $result" }
            $checks+=$count
        }
        if ($errors.Count) { throw ($errors -join [Environment]::NewLine) }
        [ordered]@{ok=$true;templates=$catalog.id;gameplay=[bool]$Gameplay;checks=$checks;rejected=$rejected} | ConvertTo-Json -Compress
    } finally {
        $env:PATH,$env:WANG_EXE,$env:WANG_HOME,$env:WANG_AOT_SRC,$env:BLACKENGINE_BUNDLE,
            $env:BLACKENGINE_MIRROR,$env:BLACKENGINE_OFFLINE,$env:BLACKENGINE_RUNTIME_ROOT=$old
        Close-BeRunCache $run
    }
    return
}
if ($ModulePlayer) {
    # A single staged Player boundary in an isolated lease. No graphics SDK,
    # window, download, installer or export. The project is generated here.
    . "$PSScriptRoot/player-boundary.ps1"
    $run=New-BeRunCache
    try {
        $wang=Get-Wang
        $project=Join-Path $run.FullName 'Project'
        $stage=Join-Path $run.FullName 'Player'
        $entry="$stage/src/PlayerGeometry.wang"
        $set="$stage/modules"
        [void][IO.Directory]::CreateDirectory("$stage/tests")
        $null=& $cli -Action Create -Project $project -Id $ModulePlayer -ScenePreset gameplay
        $fixtures="$engine/tests/fixtures/module-stripping"
        if ($WithPackages) {
            $proposal=& "$PSScriptRoot/be.ps1" package plan $project action_timing motion | ConvertFrom-Json -DateKind String
            if (!$proposal.ok) { throw 'Missing optional package proposal' }
            [IO.File]::AppendAllText("$project/wang.toml",[string][char]10+$proposal.dependencyToml)
            [IO.File]::WriteAllText("$project/wang.lock",$proposal.lockCandidate)
        }
        $null=& "$PSScriptRoot/be.ps1" modules init $project
        if ($WithPackages) {
            $policy=Get-Content -LiteralPath "$project/game.modules.json" -Raw | ConvertFrom-Json -AsHashtable
            foreach ($name in 'Clock','DamageHud') {
                [IO.File]::Copy("$fixtures/$name.wang.in","$project/src/$name.wang")
                $policy.modules+=@(@{name=$name;file="src/$name.wang"})
            }
            $policy.preserve=@('Clock')
            $game=$policy.modules | Where-Object { $_.file -ceq 'src/gameplay.wang' }
            $game.optionalReferences=@('DamageHud')
            [IO.File]::WriteAllText("$project/game.modules.json",($policy | ConvertTo-Json -Depth 12))
        }
        Copy-Item -LiteralPath "$engine/wang.toml" -Destination $stage
        $inputGraph=Invoke-BeProcess $wang @('package-graph',"$engine/src/PlayerGeometry.wang",'--json') 45 | ConvertFrom-Json -Depth 80
        foreach ($dep in $inputGraph.graph.modules) {
            if ($dep.kind -eq 'embedded') { continue }
            if ($dep.kind -cne 'local' -or $dep.file -cnotmatch '\Asrc/(?:[A-Za-z0-9_-]+/)*[A-Za-z0-9_-]+\.wang\z') {
                throw "Unexpected geometry dependency: $($dep.file)"
            }
            $output=Join-Path $stage $dep.file
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($output))
            [IO.File]::Copy((Join-Path $engine $dep.file),$output)
        }
        $case=if ($WithPackages) { 'Clock' } else { 'PlayerFrame' }
        $testSource=[IO.File]::ReadAllText("$fixtures/$case.test.wang.in")
        if ($case -ceq 'PlayerFrame') {
            $frameField=if ($ModulePlayer -ceq 'demo2d') {'info'} else {'poses'}
            $testSource=$testSource.Replace('__FRAME_FIELD__',$frameField)
            if ($ModulePlayer -ceq 'demo2d') {
                $testSource+=[char]10+[IO.File]::ReadAllText("$fixtures/PlayerSprites.test.wang.in")
            }
        }
        [IO.File]::WriteAllText("$stage/tests/$case.test.wang",$testSource)
        $receipt=& "$PSScriptRoot/build-wanglib.ps1" -WangExe $wang -Action Build -Source $project -Platform web -PlayerEntry $entry -StripLevel high -Out $set | ConvertFrom-Json
        Assert-BePublishedModules $set $receipt
        if (!$receipt.wbcComplete -or $receipt.plan.level -cne 'high') { throw "Incomplete gameplay WBC: $($receipt.blocked)" }
        $graph=Invoke-BeProcess $wang @('package-graph',$entry,'--json') 45 | ConvertFrom-Json -Depth 80
        $actual=@($graph.graph.modules.file | Where-Object { $_ -cmatch '^src/(project/|BeGameModules_)' })
        $expected=@($receipt.compiled | Where-Object { $_ -cmatch '^src/' })
        if (!$actual.Count -or @(Compare-Object $actual $expected -CaseSensitive).Count) { throw 'Different staged and compiled gameplay modules' }
        if ($WithPackages) {
            $kept='vendor/action-timing/src/ActionTiming.wang'
            $dropped='vendor/damage-motion/src/Lib.wang'
            if ($receipt.compiled -cnotcontains $kept -or ![IO.File]::Exists("$stage/$kept") -or
                $receipt.compiled -ccontains $dropped -or [IO.Path]::Exists("$stage/vendor/damage-motion") -or
                [IO.File]::Exists("$stage/src/project/DamageHud.wang")) { throw 'Package mismatch in Player stage' }
            $medium="$($run.FullName)/medium"
            $other=& "$PSScriptRoot/be.ps1" modules build $project $medium medium web | ConvertFrom-Json
            if (!$other.wbcComplete -or $other.compiled -cnotcontains $dropped -or $other.compiled -cnotcontains $kept) {
                throw 'Medium level did not retain both packages'
            }
            try { $null=& "$PSScriptRoot/be.ps1" modules check-update $set $medium; throw 'Accepted dropped modules' }
            catch { if ($_ -notmatch 'module_not_in_player') { throw } }
            "PASS high keeps timing only, medium adds damage motion, incompatible update refused"
        }
        Push-Location $stage
        try {
            $test=@('test',"tests/$case.test.wang",'--strict','-j','1')
            Invoke-BeProcess $wang $test 60
            Invoke-BeProcess $wang ($test+@('--native','--native-cache-dir',"$engine/build/native-tests")) 90
        } finally { Pop-Location }
        "PASS $ModulePlayer gameplay boundary on host VM/native, web WBC modules=$($actual.Count) methods=$($receipt.methods)"
    } finally { Close-BeRunCache $run }
    return
}
function Get-SourceSnapshot([string]$Path) {
    Get-ChildItem -LiteralPath $Path -Force -Recurse -File | Sort-Object FullName |
        ForEach-Object { "$($_.FullName) $((Get-FileHash -LiteralPath $_.FullName).Hash)" }
}
function Test-TemplateProject([string]$root,$row) {
    if (!$row.available) { throw "Missing or modified template: $($row.id)" }
    $before=Get-SourceSnapshot $row.source
    $dir="$root/示例 $($row.id)"
    $meta=& $cli -Action Create -Project $dir -Id $row.id | ConvertFrom-Json
    if ($meta.render.id -cne $row.id.Substring(4)) { throw 'Default render preset mismatch' }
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
        if ($action -eq 'Test') {
            foreach ($tag in 'start','mid','end') {
                $shot = Join-Path $dir "build/shots/$($row.id)-$tag.png"
                $header = [byte[]]::new(24)
                $stream = [IO.File]::OpenRead($shot)
                try { $stream.ReadExactly($header,0,$header.Length) } finally { $stream.Dispose() }
                $width = [System.Buffers.Binary.BinaryPrimitives]::ReadUInt32BigEndian([byte[]]$header[16..19])
                $height = [System.Buffers.Binary.BinaryPrimitives]::ReadUInt32BigEndian([byte[]]$header[20..23])
                if ($width -ne $settings.width -or $height -ne $settings.height) {
                    throw "Replay size ${width}x${height} differs from project settings in $shot"
                }
            }
        }
    }
    if (Compare-Object $before (Get-SourceSnapshot $row.source)) { throw 'Template source changed' }
}
function Test-RenderProfiles([string]$root) {
    $be = "$PSScriptRoot/be.ps1"
    $rows = & $be init template | ConvertFrom-Json
    if (($rows.id -join ',') -cne '2d,3d,hd2d') { throw 'Missing render presets' }
    foreach ($row in $rows) {
        $dir = "$root/init $($row.id)"
        $meta = & $be init template $row.id $dir | ConvertFrom-Json
        $info = & $cli -Action Info -Project $dir | ConvertFrom-Json
        $world = $row.id -ne '2d'
        $sprite = $row.id -ne '3d'
        if ($info.render.id -cne $row.id -or $meta.render.spatial -ne $world -or
            $meta.render.sprites -ne $sprite -or ($meta.template -eq 'demo3d') -ne $world) {
            throw 'Render preset and template disagree'
        }
        foreach ($flag in 'dynamicGi','virtualGeometry','virtualShadows') {
            if ($row.$flag -ne $world -or $info.render.$flag -ne $world -or $meta.render.$flag -ne $world) {
                throw "Wrong default for $flag in $($row.id)"
            }
        }
        if ([IO.File]::Exists("$dir/src/WorldRender.wang") -ne $world -or
            [IO.File]::Exists("$dir/src/SpriteRender.wang") -ne $sprite) { throw 'Wrong render entry points' }
        foreach ($file in 'graphics/VirtualGeometry','render/DynamicGi','render/VirtualShadowMap','render/RayTracingAccel') {
            if ([IO.File]::Exists("$dir/src/be/$file.wang") -ne $world) { throw "Wrong dependency $file" }
        }
        if ([IO.File]::Exists("$dir/src/be/render/SpriteLighting.wang") -ne $sprite -or
            [IO.File]::Exists("$dir/assets/sprites.png") -ne $sprite) { throw 'Wrong sprite inventory' }
        if (!$CreateOnly) { & $cli -Action Check -Project $dir }
    }
    try {
        & $cli -Action Create -Project "$root/mismatch" -Id demo2d -RenderPreset 3d
        throw 'Mismatched profile accepted'
    } catch { if ($_.Exception.Message -notmatch 'Incompatible render profile') { throw } }
    if ([IO.Path]::Exists("$root/mismatch")) { throw 'Mismatched profile left output' }
    'PASS init template 2d, 3d, hd2d and rejected mismatched profile'
}
function Test-TemplateIntegrity([string]$root) {
    # Tamper only with a private fixture, without a repository or a compiler.
    $mirror="$root/fixture"
    [void][IO.Directory]::CreateDirectory("$mirror/tools")
    [void][IO.Directory]::CreateDirectory("$mirror/templates")
    $scriptPath="$mirror/tools/templates.ps1"
    [IO.File]::Copy($cli,$scriptPath)
    foreach ($entry in 'catalog.json','previews','sources','render-presets.ps1') {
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
    Test-RenderProfiles $run.FullName
    Test-TemplateIntegrity $run.FullName
} finally {
    Close-BeRunCache $run
}
