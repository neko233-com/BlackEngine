#requires -Version 7.7
# A host-native Full tree, disposable unless a fresh -Out is requested.
# Git only serves the loopback fixture.
# Nothing installs to the user's account. No interactive Editor or game.
[CmdletBinding()]
param([string]$Model,[string]$WangExe,[switch]$Context,[string]$Out)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
. "$PSScriptRoot/tests/LocalGitHttp.ps1"
if (Get-BeInstalledBundle) { throw 'Run the desktop staging check in a source checkout' }
if ($Model) { $Model=(Get-Item -LiteralPath $Model -ErrorAction Stop).FullName }
if ($Out) {
    $Out=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Out)
    if ([IO.Path]::Exists($Out)) {throw 'Release staging requires a new output directory'}
}
function Assert-BeAgentRefusal([string]$Command){
    $report=& $Command agent tools | ConvertFrom-Json
    if(!$LASTEXITCODE -or $report.ok -or $report.error -notmatch 'installed tool|tool verification'){throw 'Missing agent must never run or auto-compile'}
}
function Assert-BePortableApp([string]$File,[string[]]$ForbiddenRoots) {
    # Validate compiler-generated references without loading a full image.
    $needles=@($ForbiddenRoots | Where-Object { $_ -and $_.Length -gt 4 } |
        ForEach-Object { $_; $_.Replace('\','/') } | Sort-Object -Unique)
    if (!$needles.Count) {return}
    $overlap=($needles|ForEach-Object {$_.Length}|Measure-Object -Maximum).Maximum
    $text=[IO.StreamReader]::new($File,[Text.UTF8Encoding]::new($false,$false),$false,64KB)
    try {
        $chars=[char[]]::new(64KB)
        $tail=''
        while (($n=$text.Read($chars,0,$chars.Length)) -gt 0) {
            $row=$tail+[string]::new($chars,0,$n)
            foreach ($prefix in $needles) {
                if ($row.Contains($prefix,[StringComparison]::OrdinalIgnoreCase)) {
                    throw "Build machine path in $([IO.Path]::GetFileName($File))"
                }
            }
            $tail=$row.Substring([Math]::Max(0,[int]($row.Length-$overlap)))
        }
    } finally {$text.Dispose()}
}
$dist="$PSScriptRoot/desktop-distribution.ps1"
$lease=New-BeRunCache
$base=$lease.FullName
$staged=if ($Out) {$Out} else {"$base/Engine 测试"}
$before=@{}
$keys=@('WANG_HOME','WANG_EXE','CC','TARGET_CC','BLACKENGINE_MIRROR','BLACKENGINE_OFFLINE',
    'BLACKENGINE_RUNTIME_ROOT','HOME','USERPROFILE','PATH','BLACKENGINE_PROJECT')
foreach ($key in $keys) { $before[$key]=[Environment]::GetEnvironmentVariable($key) }
$service=$null
try {
    . "$PSScriptRoot/../editor/tools/resolve-compiler.ps1"
    $selected=if ($WangExe) { Resolve-PublishedEditorCompiler $WangExe } else { Resolve-PublishedEditorCompiler }
    $compilerMirror=Split-Path $selected
    $selected=(Get-FileHash -LiteralPath $selected).Hash
    $clock=[Diagnostics.Stopwatch]::StartNew()
    $build=& $dist -Action Stage -Profile Full -Out $staged -WangExe $WangExe | ConvertFrom-Json
    $buildMs=$clock.ElapsedMilliseconds
    if (!$build.ok -or $build.apps.Count -ne 10 -or ($build.apps -match '^(pet|reef|dungeon)$') -or $build.compiler -ne $selected) {throw 'Incomplete or inconsistent Full profile'}
    foreach ($app in 'agent','gltf-inspect','package-inspect','module-pack') {
        if ($app -cnotin $build.apps) {throw "Missing authoring app $app"}
    }
    $bundle="$staged/bootstrap/$($build.target)"
    $roots=@((Split-Path $PSScriptRoot),$HOME,$env:USERPROFILE)
    foreach ($image in Get-ChildItem -LiteralPath "$bundle/bin" -File) {Assert-BePortableApp $image.FullName $roots}
    if (Get-ChildItem -LiteralPath $bundle -Filter 'blackengine-wang-*' -File) {throw 'Unexpected bundled compiler'}
    $service=Start-BeLocalGitHttp -Work $base -DelayMs 150
    $a,$b=$service.Repos
    $client=[IO.Directory]::CreateDirectory("$base/Consumer 甲").FullName
    $one=[ordered]@{url=$a.Url;ref='refs/tags/v1.0.0';commit=$a.Commit}
    $two=[ordered]@{url=$b.ErrorUrl;ref='refs/heads/main';commit=$b.Commit;mirror=$b.Mirror}
    $queue=[ordered]@{format='wang-fetch/1';packages=@($one,$two,$one)}
    [IO.File]::WriteAllText("$client/lock.json",($queue | ConvertTo-Json -Depth 5 -Compress))
    $private=[IO.Directory]::CreateDirectory("$base/Private home").FullName
    $env:HOME=$private
    $env:USERPROFILE=$private
    $env:PATH=[IO.Directory]::CreateDirectory("$base/no tools").FullName
    $env:BLACKENGINE_RUNTIME_ROOT="$private/Toolchains"
    foreach ($key in 'CC','TARGET_CC','WANG_HOME','WANG_EXE','BLACKENGINE_PROJECT','BLACKENGINE_MIRROR','BLACKENGINE_OFFLINE') {
        [Environment]::SetEnvironmentVariable($key,$null)
    }
    Push-Location -LiteralPath $client
    try {
        if (Get-Command git,cc,wang,node,curl -CommandType Application -ErrorAction SilentlyContinue) {throw 'Unexpected tool on consumer PATH'}
        $be="$staged/$(Get-BeExecutableName be)"
        if(Get-ChildItem $staged -Recurse -File | Where-Object Extension -in '.ps1','.psm1','.psd1'){throw 'Unexpected shell entry in native install'}
        # A separate, deliberately incomplete installation must refuse either
        # an absent agent or an executable with the wrong digest.
        $bad="$base/Agent unavailable"
        $dir="$bad/bootstrap/$($build.target)"
        [void][IO.Directory]::CreateDirectory("$bad/tools")
        [void][IO.Directory]::CreateDirectory("$dir/bin")
        $copy="$bad/$(Get-BeExecutableName be)"
        [IO.File]::Copy($be,$copy)
        [IO.File]::Copy("$staged/tools/downloads.lock.json","$bad/tools/downloads.lock.json")
        [IO.File]::Copy("$bundle/runtime.json","$dir/runtime.json")
        Assert-BeAgentRefusal $copy
        [IO.File]::WriteAllText("$dir/bin/$(Get-BeExecutableName AgentCli)",'wrong')
        Assert-BeAgentRefusal $copy
        # The first process must not need a compiler, a source tree or setup.
        # Compose two parts in memory and undo/redo them as one transaction.
        $tools=& $be agent tools | ConvertFrom-Json
        foreach ($name in 'editor.prefab.compose','editor.stats','editor.undo','editor.redo') {
            if (@($tools.tools.name -ceq $name).Count -ne 1) {throw "Missing or duplicate Agent tool: $name"}
        }
        $compose='[{"tool":"editor.stats"},{"tool":"editor.prefab.compose","args":{"name":"Deck","gameObjects":[{"localId":9,"name":"Ace","mesh":"cube"},{"localId":15,"name":"Crown","mesh":"pyramid"}]}},{"tool":"editor.undo"},{"tool":"editor.redo"},{"tool":"editor.stats"}]'
        $rows=& $be agent batch $compose | ConvertFrom-Json -NoEnumerate
        if ($rows.Count -ne 5 -or @($rows | Where-Object { !$_.ok }).Count) { throw 'Agent Prefab batch failed' }
        $initial=$rows[0].entities
        $placed=$rows[1]
        if ($placed.dryRun -or $placed.mapping.Count -ne 2 -or $placed.mapping[0].localId -ne 9 -or
            $placed.mapping[1].localId -ne 15 -or $placed.mapping[0].id -eq $placed.mapping[1].id -or
            $placed.selected -ne $placed.mapping[0].id -or !$rows[2].undone -or $rows[2].entities -ne $initial -or
            !$rows[3].redone -or $rows[3].entities -ne ($initial+2) -or $rows[4].entities -ne ($initial+2)) {
            throw 'Installed Agent did not apply or replay one Prefab transaction'
        }
        $fresh=& $be agent call editor.stats | ConvertFrom-Json
        if (!$fresh.ok -or $fresh.entities -ne $initial -or $fresh.selected -ne $rows[0].selected) {
            throw 'Agent state escaped the in-memory batch'
        }
        $clock.Restart()
        $start=& $be editor startup-check | ConvertFrom-Json
        $next=& $be editor startup-check | ConvertFrom-Json
        $startMs=$clock.ElapsedMilliseconds
        if (!$start.ok -or $start.created -or $next.created -or !$next.ok -or $start.mode -cne 'project-hub' -or
            $next.mode -cne 'project-hub' -or $start.project -cne '' -or $next.project -cne '' -or
            [IO.Directory]::Exists("$private/BlackEngine/Projects/Untitled")) { throw 'Unexpected project creation at startup' }
        $first=& $be new "$private/First game" | ConvertFrom-Json
        if (!$first.ok -or ![IO.File]::Exists("$($first.project)/assets/main.scene")) {throw 'Explicit project creation failed'}
        $guide="$($first.project)/AGENTS.md"
        if ((Get-FileHash -LiteralPath $guide).Hash -cne (Get-FileHash -LiteralPath "$staged/templates/PROJECT-DESKTOP-AGENTS.md").Hash) {
            throw 'The new project did not receive the installed-project Agent instructions'
        }
        # Only edit the isolated, newly created starter. The installation
        # must remain byte-identical. This must work before a compiler is set up.
        $features=& $be editor inspect $first.project agent | ConvertFrom-Json
        $settings=& $be editor inspect $first.project game | ConvertFrom-Json
        $speed=if ($settings.value.speed -eq 4) {3} else {4}
        $preview=& $be editor preview $first.project game --expect $settings.revision --speed $speed | ConvertFrom-Json
        $current=& $be editor inspect $first.project game | ConvertFrom-Json
        if ($features.format -cne 'be.agent/1' -or $features.expectNext -cne '--expect-next' -or !$preview.preview -or !$preview.changed -or
            $preview.changedFields.Count -ne 1 -or $preview.changedFields[0] -cne 'speed' -or
            $current.revision -cne $settings.revision) {throw 'Installed agent preview changed the project or produced an incorrect diff'}
        $applied=& $be editor patch $first.project game --expect $settings.revision --expect-next $preview.nextRevision --speed $speed | ConvertFrom-Json
        if ($applied.revision -cne $preview.nextRevision -or $applied.value.speed -ne $speed) {throw 'Installed agent application differs from preview'}
        # Exercise a local multi-node transaction before setup in the same
        # disposable starter. No project paths or source scripts cross the wire.
        $sceneFile="$($first.project)/assets/main.scene"
        $scene=Get-Content -LiteralPath $sceneFile -Raw | ConvertFrom-Json -AsHashtable
        if ($scene.nodes.Count -ne 1 -or (Test-Path "$($first.project)/src/gameplay.wang")) { throw 'Expected a blank starter' }
        foreach ($id in 1,2) {
            $scene.nodes+=@{id=$id;name="Cube $id";mesh='cube';position=@($id,1,0);scale=@(1,1,1);rgb='FFFFFF'}
        }
        $scene | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $sceneFile
        $page=& $be editor inspect $first.project scene --query cube --limit 2 | ConvertFrom-Json -DateKind String
        if ($features.batch.option -cne '--edits' -or $page.items.Count -ne 2) { throw 'Missing scene batch capability or nodes' }
        $edits=ConvertTo-Json -Compress -InputObject @(
            @{id=$page.items[1].id;name='右侧 灯';yaw=12}
            @{id=$page.items[0].id;name='左侧 灯'}
        )
        $options=@('scene','--expect',$page.revision,'--edits',$edits)
        $plan=& $be editor preview $first.project @options | ConvertFrom-Json -DateKind String
        $scenePath=Join-Path $first.project $page.file
        if (!$plan.preview -or !$plan.changed -or $plan.items.Count -ne 2 -or
            $plan.items[0].id -ne $page.items[1].id -or $plan.items[0].after.yaw -ne 12 -or
            (Get-FileHash -LiteralPath $scenePath).Hash -ne $page.revision) { throw 'Installed scene preview mismatch' }
        $saved=& $be editor patch $first.project @options --expect-next $plan.nextRevision | ConvertFrom-Json -DateKind String
        $node=& $be editor inspect $first.project scene --node $page.items[0].id --expect $plan.nextRevision | ConvertFrom-Json -DateKind String
        if ($saved.preview -or $saved.nextRevision -cne $plan.nextRevision -or $node.value.name -cne '左侧 灯' -or
            $node.revision -cne $saved.nextRevision -or (Get-FileHash -LiteralPath $scenePath).Hash -ne $saved.nextRevision) {
            throw 'Installed scene batch did not match the planned revision'
        }
        $clock.Restart()
        $cold=& $be wang status | ConvertFrom-Json
        if ($cold.installed) {throw 'Editor or Agent eagerly installed the compiler'}
        $compiler=& $be wang download --offline --mirror $compilerMirror | ConvertFrom-Json
        if ($compiler.cacheHit -or $compiler.source -ne 'mirror' -or $compiler.sha256 -ne $selected) {throw 'Wrong standalone compiler'}
        $ready=& $be setup --offline --jobs 2 | ConvertFrom-Json
        $verified=& $be setup --offline --verify | ConvertFrom-Json
        $setupMs=$clock.ElapsedMilliseconds
        if (!$ready.cacheHit -or !$verified.cacheHit -or $ready.runtime -cne $verified.runtime -or
            (Get-FileHash -LiteralPath $verified.wangExe).Hash -ne $build.compiler) { throw 'Isolated offline toolchain mismatch' }
        $env:WANG_EXE="$base/not-a-compiler"
        try {
            $resolved=(& $be wang verify | ConvertFrom-Json).wangExe
            if ($resolved -cne $verified.wangExe) {throw 'Installed compiler resolution selected an external executable'}
        } finally { $env:WANG_EXE=$null }
        $diag=& $be doctor | ConvertFrom-Json
        if (!$diag.ok -or $diag.origin -cne 'Installed') {throw "Desktop probe failed: $($diag | ConvertTo-Json -Compress)"}
        $clock.Restart()
        $batch=@('plugin','batch','lock.json','--into','Libs','--jobs','2')
        $result=& $be @batch | ConvertFrom-Json
        $cold=$clock.ElapsedMilliseconds
        $clock.Restart()
        $reuse=& $be @batch | ConvertFrom-Json
        $warm=$clock.ElapsedMilliseconds
        $check=& $be plugin verify lock.json --into Libs | ConvertFrom-Json
        $state=Get-BeLocalGitHttpState $service
        if (!$result.ok -or $result.unique -ne 2 -or $result.reused -or !$check.ok -or !$reuse.reused -or
            $state.Peak -ne 2 -or $state.Requests -ne 4 -or $state.Active -ne 0 -or $state.Errors.Count -gt 0) {throw 'Installed parallel fetch or offline reuse failed'}
        if (Get-ChildItem -LiteralPath "$client/Libs" -Force -Recurse | Where-Object { $_.Name -match '^tests?$|[.]test[.]wang$|^[.]git$' }) {throw 'Unexpected test or repository metadata in installed modules'}
        $stats=$null
        if ($Model) {
            $modelCheck=& $be model check $Model | ConvertFrom-Json
            if (!$modelCheck.ok -or !$modelCheck.prebuilt -or !$modelCheck.headless) {throw 'Model did not use the installed viewer'}
            $stats=$modelCheck.report | Select-Object vertices,joints,triangles,textures,missingDiffuse,motion,checkedMs
        }
        if ($Context) {
            $diag=& $be doctor --context | ConvertFrom-Json
            if (!$diag.ok -or $diag.origin -cne 'Installed' -or $diag.readback -cne 'rgba8') {throw 'Installed context/readback unavailable'}
        }
    } finally { Pop-Location }
    $verifiedTree=& $dist -Action Verify -Profile Full -Out $staged | ConvertFrom-Json
    if (!$verifiedTree.ok -or $verifiedTree.sha256 -cne $build.sha256) {throw 'Desktop tree changed during use'}
    [ordered]@{ok=$true;target=$build.target;compiler=$build.compiler;files=$build.files;apps=$build.apps;stageMs=$buildMs;editorTwoStartsMs=$startMs
        projectReused=$true;agentPreviewApplied=$true;sceneBatchNodes=$saved.items.Count;agentRefusals=2;agentTools=$tools.tools.Count;agentPrefabParts=$placed.mapping.Count;agentUndoRedo=$true;relocatable=$true;consumerPath='empty';setupAndVerifyMs=$setupMs;offline=$ready.source;graphics=$diag.context
        readback=$diag.readback;fetchPeak=$state.Peak;coldMs=$cold;warmMs=$warm;warmRequests=0;model=$stats;unchanged=$true} | ConvertTo-Json -Compress -Depth 4
} finally {
    foreach ($key in $keys) { [Environment]::SetEnvironmentVariable($key,$before[$key]) }
    try { if ($service) {Stop-BeLocalGitHttp $service} } finally { Close-BeRunCache $lease }
}
