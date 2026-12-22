#requires -Version 7.7
# Web selection / server bytecode, no browser, SDK or window. Compile
# only the trusted ModuleGarden fixture inside an owned build lease.
[CmdletBinding()]
param()
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
$root=Split-Path $PSScriptRoot
$fixture="$root/tests/fixtures/module-stripping"
$cli="$PSScriptRoot/build-wanglib.ps1"
$wang=Get-Wang
$compiler=Get-BeSha256File $wang
function Invoke-Sample([string[]]$Argv) {
    $log=[Collections.Generic.List[string]]::new()
    try { Invoke-BeProcess $wang $Argv 90 -SlotWaitSeconds 30 | ForEach-Object { $log.Add([string]$_) } }
    catch { throw ($_.Exception.Message+' '+(($log|Select-Object -Last 12) -join ' ')) }
    return $log.ToArray()
}
$lease=New-BeRunCache
try {
    $base=$lease.FullName
    $project="$base/Project"
    Copy-Item -LiteralPath "$root/examples/ModuleGarden" -Destination $project -Recurse
    # ModuleGarden normally builds library-only. Select the 3D host contract
    # explicitly for this private PlayerGeometry fixture.
    $meta="$project/blackengine.project.json"
    $info=Get-Content $meta -Raw | ConvertFrom-Json -AsHashtable
    $info.template='demo3d'
    [void][IO.Directory]::CreateDirectory("$project/assets")
    [IO.File]::WriteAllText($meta,($info | ConvertTo-Json -Compress))
    Copy-Item -LiteralPath "$fixture/PackageGame.wang.in" -Destination "$project/src/gameplay.wang" -Force
    Copy-Item -LiteralPath "$fixture/PackageHud.wang.in" -Destination "$project/src/Hud.wang" -Force
    [IO.File]::WriteAllLines("$project/wang.toml",@('[package]','name = "garden-pkgs"','version = "1.0.0"','entry = "src/gameplay.wang"'))
    $plan=& "$PSScriptRoot/be.ps1" package plan $project srp apv live2d vfx_graph | ConvertFrom-Json
    if (!$plan.ok -or $plan.lockOrder.Count -ne 6) { throw 'Missing four roots and two shared leaves' }
    [IO.File]::AppendAllText("$project/wang.toml",$plan.dependencyToml)
    $opts=@{CacheLease=$lease;WangExe=$wang}
    $build=@{Action='Build';Source=$project;Platform='web'}
    $broken=$plan.lockCandidate.Replace("`n[[packages]]`nname = `"rendergraph`"`n","")
    if ($broken -ceq $plan.lockCandidate) { throw 'Expected a rendergraph lock row' }
    [IO.File]::WriteAllText("$project/wang.lock",$broken)
    try {
        $null=& $cli @opts @build -StripLevel medium -Out "$base/rejected"
        throw 'Accepted a missing transitive lock'
    } catch {
        if (!$_.Exception.Message.Contains('missing lock: rendergraph') -or [IO.Path]::Exists("$base/rejected")) { throw }
    }
    [IO.File]::WriteAllText("$project/wang.lock",$plan.lockCandidate)
    $geometry=Invoke-Sample @('package-graph',"$root/src/PlayerGeometry.wang",'--json') | ConvertFrom-Json -Depth 80
    $required=@(
        'vendor/BlackEngine-APV/src/ProbeVolume.wang','vendor/BlackEngine-Live2D/src/Live2D.wang',
        'vendor/BlackEngine-Live2D/src/Document.wang','vendor/BlackEngine-SRP/src/ScriptablePipeline.wang',
        'vendor/BlackEngine-RenderGraph/src/RenderGraph.wang','vendor/BlackEngine-VFXGraph/src/VFXGraph.wang',
        'vendor/BlackEngine-VFXGraph/src/GraphFile.wang','vendor/vfx/src/Vfx.wang'
    )
    $reports=[ordered]@{}
    foreach ($level in 'medium','high') {
        $stage="$base/$level"
        $entry="$stage/src/PlayerGeometry.wang"
        [void][IO.Directory]::CreateDirectory("$stage/tests")
        # Portable graphs take a package directory and its declared entry.
        [IO.File]::WriteAllLines("$stage/wang.toml",@('[package]','name = "test-player"','version = "1.0.0"',
            'entry = "src/PlayerGeometry.wang"','','[dependencies]'))
        foreach ($dep in $geometry.graph.modules) {
            if ($dep.kind -ceq 'embedded') { continue }
            if ($dep.kind -cne 'local' -or $dep.file -cnotmatch '\Asrc/(?:[A-Za-z0-9_-]+/)*[A-Za-z0-9_-]+\.wang\z') { throw 'Unexpected Player dependency' }
            $dest=Join-Path $stage $dep.file
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))
            [IO.File]::Copy((Join-Path $root $dep.file),$dest)
        }
        $r=& $cli @opts @build -PlayerEntry $entry -StripLevel $level -Out "$stage/modules" | ConvertFrom-Json
        $read=& $cli @opts -Action Verify -Source "$stage/modules" | ConvertFrom-Json
        if (!$r.wbcComplete -or $r.plan.level -cne $level -or $r.inventorySha256 -cne $read.inventorySha256 -or
            $r.target -cne 'server' -or $r.platform -cne 'web' -or $r.unresolved -ne 0) {
            throw "Invalid $level WBC receipt: $($r.blocked) $($r.unresolvedMethods)"
        }
        $actual=@($r.compiled | Where-Object { $_ -clike 'vendor/*' })
        if ($level -eq 'medium') {
            if ($r.declarations -ne 3) { throw 'Invalid RenderGraph declaration count' }
            if (@(Compare-Object $actual $required -CaseSensitive).Count) { throw "Incorrect vendor closure: $actual" }
            $files=@(Get-ChildItem "$stage/vendor" -File -Recurse -Filter '*.wang' | ForEach-Object {
                [IO.Path]::GetRelativePath($stage,$_.FullName).Replace('\','/')
            })
            if (@(Compare-Object $files $required -CaseSensitive).Count) { throw "Unexpected staged files: $files" }
            if (Select-String -LiteralPath "$stage/wang.toml" -Pattern '^(rendergraph|vfx)\s*=' -Quiet) { throw 'Transitive package became direct' }
        } elseif ($actual.Count -or [IO.Path]::Exists("$stage/vendor") -or [IO.Path]::Exists("$stage/src/project/Hud.wang")) {
            throw 'Trimmed Player contains optional sources'
        }
        Push-Location $stage
        try {
            $graph=Invoke-Sample @('package-graph','.','--json','--portable') | ConvertFrom-Json -Depth 80
            $sources=@(foreach ($m in $graph.graph.modules) {
                $id=$m.identity
                if ($id.kind -ceq 'embedded') { continue }
                if ($id.root -clike 'vendor/*') { $id.root+'/'+$id.file }
                elseif ($id.file -cmatch '^src/(project/|BeGameModules_)') { $id.file }
            })
            $wanted=@($r.compiled | Where-Object { $_ -cmatch '^(src|vendor)/' })
            if (@(Compare-Object $sources $wanted -CaseSensitive).Count) { throw "Player and WBC differ: $sources vs $wanted" }
            if ($level -eq 'medium') {
                $test='tests/PackageHud.test.wang'
                [IO.File]::Copy("$fixture/PackageHud.test.wang.in","$stage/$test")
                $null=Invoke-Sample @('check',$test,'--ownership')
                $case=@('test',$test,'--strict','-j','1')
                $null=Invoke-Sample $case
                $null=Invoke-Sample ($case+'--native')
            }
        } finally { Pop-Location }
        $reports[$level]=[ordered]@{modules=$r.compiled.Count;methods=$r.methods;vendorFiles=$actual.Count;inventory=$r.inventorySha256}
    }
    try {
        $null=& $cli @opts -Action CheckUpdate -Source "$base/high/modules" -Candidate "$base/medium/modules"
        throw 'Accepted an update restoring a trimmed module'
    } catch {
        if ($_.Exception.Message -notmatch 'module_not_in_player: ([^ ]+)') { throw }
        $blocked=$Matches[1]
    }
    # Keep the medium project files, changing only the selected imports.
    # This time the compatibility failure must name an omitted library.
    $leaves=& "$PSScriptRoot/be.ps1" package plan $project rendergraph vfx | ConvertFrom-Json
    if (!$leaves.ok -or $leaves.lockOrder.Count -ne 6) { throw 'Duplicate direct and indirect dependency' }
    [IO.File]::AppendAllText("$project/wang.toml",$leaves.dependencyToml)
    [IO.File]::WriteAllText("$project/wang.lock",$leaves.lockCandidate)
    Copy-Item -LiteralPath "$fixture/PackageLeafHud.wang.in" -Destination "$project/src/Hud.wang" -Force
    $direct=& $cli @opts @build -StripLevel medium -Out "$base/direct" | ConvertFrom-Json
    $remaining=@($direct.compiled | Where-Object { $_ -clike 'vendor/*' })
    if (!$direct.wbcComplete -or @((Compare-Object $remaining $required[0,4,7] -CaseSensitive)).Count) {
        throw "Incorrect direct dependency closure: $remaining"
    }
    try {
        $null=& $cli @opts -Action CheckUpdate -Source "$base/direct" -Candidate "$base/medium/modules"
        throw 'Accepted restoration of an omitted package'
    } catch {
        if ($_.Exception.Message -notmatch 'module_not_in_player: (vendor/[^ ]+)') { throw }
        $library=$Matches[1]
    }
    $reports['direct']=[ordered]@{modules=$direct.compiled.Count;methods=$direct.methods;vendorFiles=$remaining.Count;inventory=$direct.inventorySha256}
    if ((Get-BeSha256File $wang) -cne $compiler) { throw 'Compiler changed during test' }
    [ordered]@{ok=$true;compiler=$compiler;reports=$reports;missingLock='rendergraph';blocked=$blocked;library=$library;hud='strict VM/native'} | ConvertTo-Json -Depth 5 -Compress
} finally { Close-BeRunCache $lease }
