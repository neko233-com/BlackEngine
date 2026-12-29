#requires -Version 7.7
# Exercise only the selected, trusted Full installation. No staging or SDK setup.
param([Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Engine)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../scripts/guard.ps1"
. "$PSScriptRoot/bootstrap/runtime.ps1"

function Get-ProjectTestInventory([string]$Folder) {
    @(Get-ChildItem -LiteralPath $Folder -Force -Recurse | Sort-Object FullName | ForEach-Object {
        if ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) {throw "Unexpected link: $($_.Name)"}
        $hash=if ($_.PSIsContainer) {'dir'} else {(Get-FileHash -LiteralPath $_.FullName).Hash}
        "$($_.FullName) $($_.LastWriteTimeUtc.Ticks) $hash"
    }) -join '|'
}

$root=(Get-Item -LiteralPath $Engine).FullName
$dist=Get-Content -LiteralPath "$root/distribution.json" -Raw | ConvertFrom-Json -DateKind String
if ($dist.schema -cne 'be.desktop-distribution/1' -or $dist.profile -cne 'Full' -or $dist.target -cne (Get-BeBootstrapTarget)) {
    throw 'Expected a trusted Full desktop distribution for this host'
}
$before=Get-ProjectTestInventory $root
$fixtureGit=(Get-Command git -CommandType Application | Select-Object -First 1).Source
$saved=@{}
$run=$null
try {
    foreach ($key in 'BLACKENGINE_BUNDLE','BLACKENGINE_RUNTIME_ROOT','BLACKENGINE_OFFLINE','BLACKENGINE_MIRROR',
        'BLACKENGINE_PROJECT','WANG_HOME','WANG_EXE','CC','TARGET_CC','HOME','USERPROFILE','PATH') {
        $saved[$key]=[Environment]::GetEnvironmentVariable($key)
        [Environment]::SetEnvironmentVariable($key,$null)
    }
    $run=New-BeRunCache
    $base=$run.FullName
    $env:HOME=[IO.Directory]::CreateDirectory("$base/private home").FullName
    $env:USERPROFILE=$env:HOME
    $env:WANG_HOME=[IO.Directory]::CreateDirectory("$env:HOME/.wang").FullName
    $env:BLACKENGINE_RUNTIME_ROOT="$env:HOME/toolchains"
    $env:BLACKENGINE_OFFLINE='1'
    . "$PSScriptRoot/tests/DemoFixture.ps1"
    Copy-BeDemoFixture (Split-Path $PSScriptRoot) $root demo3d $fixtureGit
    $env:PATH=[IO.Directory]::CreateDirectory("$base/no tools").FullName
    if (Get-Command git,wang,cc,node,curl -CommandType Application -ErrorAction SilentlyContinue) {throw 'Unexpected consumer tool on PATH'}

    Push-Location -LiteralPath $base
    try {
        $be=Join-Path $root $(if($IsWindows){'be.exe'}else{'be'})
        $project=Join-Path $base '用户项目 Demo3D'
        $null=& $be template init demo3d $project
        if($LASTEXITCODE){throw 'Demo3D initialization failed'}
        $info=Get-Content "$project/blackengine.project.json" -Raw|ConvertFrom-Json
        $locked=& $be demo require demo3d |ConvertFrom-Json
        [IO.File]::Copy("$($locked.root)/assets/models.scene.json","$project/assets/main.scene",$true)
        if ($info.template -cne 'demo3d' -or $info.scene -cne 'assets/main.scene') {throw 'Unexpected Demo3D project'}
        $asset='assets/models/orbit.glb'
        $model=Get-Item -LiteralPath "$project/$asset"
        $digest=(Get-FileHash -LiteralPath $model.FullName).Hash.ToLowerInvariant()
        $bin="$root/bootstrap/$($dist.target)/bin"
        $ext=if ($IsWindows) {'.exe'} else {''}
        if (![IO.File]::Exists("$bin/GltfInspect$ext")) {throw 'Missing installed GltfInspect'}
        $glb=& $be asset gltf $project $asset | ConvertFrom-Json
        $meta=Get-Content -LiteralPath "$project/$asset.meta" -Raw | ConvertFrom-Json
        if ($glb.format -cne 'blackengine.gltf/1' -or $glb.asset -cne $asset -or $glb.container -cne 'glb' -or
            $glb.guid -cnotmatch '\A[0-9a-f]{12}4[0-9a-f]{3}[89ab][0-9a-f]{15}\z' -or $meta.guid -cne $glb.guid -or
            $glb.sha256 -cne $digest -or $glb.bytes -ne $model.Length -or $glb.meshes -ne 8 -or $glb.triangles -le 0) {
            throw 'Installed asset command did not inspect the original orbit.glb or write its matching GUID'
        }
        $rows=@((Get-Content "$project/assets/main.scene" -Raw|ConvertFrom-Json -Depth 40).nodes|Where-Object mesh -ceq 'models/orbit.glb')
        if (($rows.meshIndex -join ',') -cne '0,1,2,3,4,5,6,7' -or @($rows | Where-Object mesh -CNE 'models/orbit.glb').Count) {
            throw 'Unexpected models scene mesh bindings'
        }
        # The editor must load all original mesh slots via both the renamed asset and its stable ID.
        $scene="$project/assets/main.scene"
        $source=[IO.File]::ReadAllText($scene)
        $renamed='模型/海岸 01.glb'
        $null=[IO.Directory]::CreateDirectory("$project/assets/模型")
        foreach ($suffix in '','.meta') { [IO.File]::Move("$project/$asset$suffix","$project/assets/$renamed$suffix") }
        $id=($source | ConvertFrom-Json -Depth 40).nodes.Where({$_.mesh -ceq 'models/orbit.glb'},'First')[0].id
        foreach ($mesh in $renamed,("guid:"+$glb.guid)) {
            $body=$source.Replace('models/orbit.glb',$mesh)
            [IO.File]::WriteAllText($scene,$body)
            $revision=(Get-FileHash -LiteralPath $scene).Hash.ToLowerInvariant()
            $node=& $be editor inspect $project scene --node $id --expect $revision | ConvertFrom-Json -DateKind String
            if ($node.value.mesh -cne $mesh -or $node.value.meshIndex -ne 0 -or $node.revision -cne $revision) {
                throw 'The native editor could not read the relocated model'
            }
        }
        if ((Get-FileHash -LiteralPath "$project/assets/$renamed").Hash -ne $digest) {throw 'Relocation changed the model bytes'}

        if (![IO.File]::Exists("$bin/PackageInspect$ext")) {throw 'Missing installed PackageInspect'}
        $snapshot=Get-ProjectTestInventory $project
        $list=& $be package list | ConvertFrom-Json
        if (!$list.ok -or 'input' -cnotin $list.packages.alias -or 'tween' -cnotin $list.packages.alias -or 'wjson' -cnotin $list.packages.alias) {
            throw 'Incomplete installed package catalog'
        }
        $plan=& $be package plan $project input | ConvertFrom-Json
        if (!$plan.ok -or $plan.lockVerified -or $plan.cacheVerified -or ($plan.lockOrder -join ',') -cne 'input,wjson' -or
            $plan.dependencyToml -cnotmatch '(?m)^input = ' -or $plan.lockCandidate -cnotmatch 'name = "wjson"') {
            throw 'Expected an offline input plan with the wjson dependency and no installed lock or cache'
        }
        if ((Get-ProjectTestInventory $project) -cne $snapshot) {throw 'Package preview changed the project'}
    } finally { Pop-Location }
} finally {
    try {
        if ($run) {Close-BeRunCache $run}
    } finally {
        foreach ($key in $saved.Keys) {[Environment]::SetEnvironmentVariable($key,$saved[$key])}
    }
    if ((Get-ProjectTestInventory $root) -cne $before) {throw 'Installed tree changed during project checks'}
}
[ordered]@{ok=$true;release=$dist.release;target=$dist.target;template=$info.template;asset=$asset;meshes=$glb.meshes
    triangles=$glb.triangles;bindings=$rows.Count;catalog=$list.packages.Count;plan=$plan.lockOrder;offline=$true
    movedGlb=$true;guidResolved=$true;installationUnchanged=$true;packagePreviewReadOnly=$true} | ConvertTo-Json -Compress
