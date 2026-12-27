#requires -Version 7.7
# Offline only. Use a disposable project, a local Git object store and the real Wang CLI.
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/../scripts/guard.ps1"
$tool="$PSScriptRoot/build-target.ps1"
$sample="$PSScriptRoot/../editor/examples/build-target"
$url='https://example.invalid/scene-pack.git'

function Assert-TargetRejected([scriptblock]$Command,[string]$Pattern) {
    try {$null=& $Command} catch {
        if ($_.Exception.Message -notmatch $Pattern) {throw}
        return
    }
    throw "Unexpectedly accepted $Pattern"
}

function Test-LocalGitInstall([string]$Game,[string]$Workspace,[switch]$Nested) {
    # Reuse the production path checks and object reader. Substitute only the
    # network transfer with a fetch from a known local fixture, never an input URL.
    . $tool -Project $Game -Action List | Out-Null
    $git=(Get-Command git -CommandType Application | Select-Object -First 1).Source
    $src=[IO.Directory]::CreateDirectory("$Workspace/src").FullName
    $bare=[IO.Directory]::CreateDirectory("$Workspace/bare").FullName
    $null=Invoke-TargetGit $git $src @('init','--template=','--quiet','.')
    $null=Invoke-TargetGit $git $bare @('init','--bare','--template=','--quiet','.')
    $base=if ($Nested) {"$src/Editor/BuildTargets/scene-pack"} else {$src}
    [void][IO.Directory]::CreateDirectory("$base/lib")
    foreach ($f in 'target.json','Build.wang') {[IO.File]::Copy("$sample/$f","$base/$f")}
    [IO.File]::WriteAllText("$base/lib/Labels.wang",'pub fn Name()->string{return "演示";}')
    [IO.File]::WriteAllText("$base/ignored.ps1","throw 'never execute'")
    [IO.File]::WriteAllText("$base/ignored.txt",'not a target source')
    $null=Invoke-TargetGit $git $src @('add','--','.')
    function Fetch-Fixture {
        $tree=(Invoke-TargetGit $git $src @('write-tree')).Trim()
        $sha=(Invoke-TargetGit $git $src @('-c','user.name=fixture','-c','user.email=test@example.invalid',
            'commit-tree',$tree,'-m','test fixture')).Trim()
        $null=Invoke-BeProcess $git @('--no-replace-objects','-C',$bare,'-c','protocol.allow=never','-c','protocol.file.allow=always',
            '-c',"core.hooksPath=$bare/no-hooks",'fetch','--quiet','--no-tags','--no-recurse-submodules','--depth=1','--',$src,$sha) 30 -SlotWaitSeconds 30
        return $sha
    }
    $sha=Fetch-Fixture
    Assert-TargetRejected {Install-TargetTree $git $bare 'scene-pack' $url ('a'*40)} 'differs from the pinned'
    Assert-TargetRejected {Install-TargetTree $git $bare 'another' $url $sha} 'ID|needs target.json'
    $result=Install-TargetTree $git $bare 'scene-pack' $url $sha
    $installed="$Game/Editor/BuildTargets/scene-pack"
    $audit=Get-Content -LiteralPath "$installed/source.json" -Raw | ConvertFrom-Json -AsHashtable
    if (!$result.ok -or $result.files -ne 3 -or $audit.commit -cne $sha -or $audit.repository -cne $url -or
        (Test-Path "$installed/ignored.*") -or (Test-Path "$installed/.git") -or (Test-Path "$Game/build") -or
        (Get-ChildItem -Force -LiteralPath "$Game/Editor/BuildTargets" -Filter '.install-*')) {throw 'Incorrect Git installation'}
    foreach ($entry in 'target.json','Build.wang','lib/Labels.wang') {
        $hash=(Get-FileHash -LiteralPath "$installed/$entry").Hash.ToLowerInvariant()
        if ($audit.files[$entry] -cne $hash -or (Get-FileHash -LiteralPath "$base/$entry").Hash -ine $hash) {throw 'Source digest mismatch'}
    }
    Assert-TargetRejected {& $tool -Project $Game -Action Install -Target scene-pack -Repository $url -Commit $sha -Trusted} 'already exists'
    if (!$Nested) {
        $oid=(Invoke-TargetGit $git $src @('rev-parse','--verify',':Build.wang')).Trim()
        $null=Invoke-TargetGit $git $src @('update-index','--add','--cacheinfo',"120000,$oid,Alias.wang")
        $bad=Fetch-Fixture
        Assert-TargetRejected {Install-TargetTree $git $bare 'scene-pack' $url $bad} 'Links and submodules'
    }
}

$lease=New-BeRunCache
$oldWang=$env:WANG_EXE
try {
    $compiler=Get-Wang
    $homeDir=$lease.FullName
    $game="$homeDir/构建 Game"
    & "$PSScriptRoot/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $game | Out-Null
    $tracked=@('blackengine.project.json','player.settings.json','game.settings.json','assets/main.scene') | ForEach-Object {"$game/$_"}
    $before=(Get-FileHash -LiteralPath $tracked).Hash -join ','
    $options=@{Project=$game;Target='scene-pack'}
    $env:WANG_EXE="$homeDir/missing-wang"
    $list=& $tool -Project $game -Action List | ConvertFrom-Json
    if (@($list.targets | Where-Object id -CEQ 'scene-pack').Count -or (Test-Path "$game/build") -or (Test-Path "$game/Editor")) {throw 'Unexpected project target'}
    Assert-TargetRejected {& $tool @options -Action Build -Trusted} 'Install a Build'
    Assert-TargetRejected {& $tool @options -Action Build} 'Trusted'
    Assert-TargetRejected {& $tool @options -Action Install -Commit ('a'*40) -Repository $url} 'Trusted'
    Assert-TargetRejected {& $tool @options -Action Install -Trusted -Commit main -Repository $url} 'full 40'
    foreach ($remote in 'file:///tmp/local','ssh://host/repo.git','https://user@host/repo','https://host/repo?secret','https://host/repo;bad') {
        Assert-TargetRejected {& $tool @options -Action Install -Trusted -Commit ('a'*40) -Repository $remote} 'HTTPS'
    }
    foreach ($id in 'windows','windows-x64','android','apk','aab','ios','web','linux','macos','wechat','douyin','taptap','../a','A','con','bad;id') {
        Assert-TargetRejected {& $tool -Project $game -Target $id -Action Plan} 'Invalid or reserved'
    }
    Assert-TargetRejected {& $tool -Project '.' -Action List} 'absolute'
    Test-LocalGitInstall $game "$homeDir/fixture-root"
    $other=[IO.Directory]::CreateDirectory("$homeDir/nested").FullName
    [IO.File]::Copy("$game/blackengine.project.json","$other/blackengine.project.json")
    Test-LocalGitInstall $other "$homeDir/fixture-subdir" -Nested
    $custom=[IO.Directory]::CreateDirectory("$game/Editor/BuildTargets/local-pack").FullName
    [IO.File]::WriteAllText("$custom/target.json",'{"format":"be.build-target/1","id":"local-pack","name":"Local","nameZh":"本地","artifact":"json"}')
    [IO.File]::WriteAllText("$custom/Build.wang",'fn main(){Panic("must not run");}')
    $rows=(& $tool -Action List -Project $game | ConvertFrom-Json).targets
    $customPlan=& $tool -Action Plan -Project $game -Target local-pack | ConvertFrom-Json -AsHashtable
    if (@($rows | Where-Object { $_.id -cin 'local-pack','scene-pack' -and $_.installed }).Count -ne 2 -or
        $customPlan.name -cne 'Local' -or $customPlan.settings.Count -ne 0) {
        throw 'Missing local target or default settings'
    }

    $custom=@{Project=$game;Target='my-export';Trusted=$true}
    $folder="$game/Editor/BuildTargets/my-export"
    Assert-TargetRejected {& $tool -Project $game -Action Add -Target 'my-export'} 'Trusted'
    $null=& $tool @custom -Action Add
    Assert-TargetRejected {& $tool @custom -Action Add} 'already exists'
    $marker="// kept across removal"
    [IO.File]::AppendAllText("$folder/Build.wang",$marker)
    $null=& $tool @custom -Action Remove
    $catalog=& $tool -Project $game -Action List | ConvertFrom-Json
    if ((Test-Path $folder) -or 'my-export' -cin $catalog.targets.id -or 'my-export' -cnotin $catalog.removed){throw 'Removal did not update the platform list'}
    $null=& $tool @custom -Action Add
    if(![IO.File]::ReadAllText("$folder/Build.wang").Contains($marker)){throw 'Re-adding a provider lost source changes'}
    $provider="$game/Editor/BuildTargets/scene-pack"
    $definition="$provider/target.json"
    $original=[IO.File]::ReadAllText($definition)
    foreach ($bad in $original.Replace('"includeSourceHash": true','"nested":[{"api_key":"do not export"}]'),
        $original.Replace('"artifact":','"artifact":"other","artifact":'),$original.Replace('"settings":','"command":'),
        ($original -replace '(?s)"settings":\s*\{[^}]*\}','"settings":[]'),('x'*16385)) {
        [IO.File]::WriteAllText($definition,$bad)
        Assert-TargetRejected {& $tool @options -Action ExportConfig} 'credentials|unique keys|Unknown target|16 KiB|must be an object'
    }
    [IO.File]::WriteAllText($definition,$original)
    $out="$game/build/targets/scene-pack"
    [void][IO.Directory]::CreateDirectory("$game/build/targets")
    $outside=[IO.Directory]::CreateDirectory("$homeDir/outside").FullName
    $linkKind=if ($IsWindows) {'Junction'} else {'SymbolicLink'}
    $null=New-Item -ItemType $linkKind -Path $out -Target $outside
    Assert-TargetRejected {& $tool @options -Action ExportConfig} 'unlinked'
    [IO.Directory]::Delete($out)
    if ([IO.File]::Exists("$outside/BuildConfig.json")) {throw 'Wrote through a link'}
    $plan=& $tool @options -Action Plan -Development
    $config=$plan | ConvertFrom-Json
    $identity=Get-Content "$game/player.settings.json" -Raw | ConvertFrom-Json
    if ($config.format -cne 'be.target-build-config/1' -or $config.build -isnot [string] -or $config.build -cne '1' -or
        $config.applicationId -cne $identity.applicationId -or $config.width -ne 1920 -or $config.height -ne 1080 -or
        !$config.settings.includeSourceHash -or !$config.development -or (Test-Path $out)) {throw 'Unexpected BuildConfig data'}
    $export=& $tool @options -Action ExportConfig -Development
    if ($export -cne $plan -or [IO.File]::ReadAllText("$out/BuildConfig.json").TrimEnd() -cne $plan -or
        (Test-Path "$out/game.bescene")) {throw 'ExportConfig must write only the planned config'}
    Assert-TargetRejected {& $tool @options -Action Build -Trusted} 'Invalid WANG_EXE'
    $env:WANG_EXE=$compiler
    $null=& $tool @custom -Action Build
    if(!(Test-Path "$game/build/targets/my-export/game.scene")){throw 'New provider could not export a scene'}
    $built=& $tool @options -Action Build -Trusted -Development | ConvertFrom-Json
    $payload=Get-Content -LiteralPath "$out/game.bescene" -Raw | ConvertFrom-Json
    if (!$built.ok -or !$payload.development -or $payload.applicationId -cne $identity.applicationId -or
        $payload.scene.format -cne 'be.scene/1' -or $payload.sourceSha256 -ine (Get-FileHash "$game/assets/main.scene").Hash) {throw 'Unexpected scene package'}
    [IO.File]::WriteAllText($definition,$original.Replace('"includeSourceHash": true','"includeSourceHash": false'))
    $null=& $tool @options -Action Build -Trusted
    $second=Get-Content -LiteralPath "$out/game.bescene" -Raw | ConvertFrom-Json -AsHashtable
    if ($second.development -or $second.Contains('sourceSha256')) {throw 'Build did not pick up the new settings'}
    # The Editor consumes exactly one host result, even if provider code logs
    # arbitrary diagnostics or emits a second, conflicting JSON document.
    [IO.File]::WriteAllText("$provider/Build.wang",'fn main(){Io.Println("diagnostic");Io.Println(Json.Stringify(Json.Object()));}')
    $lines=@(& $tool @options -Action Build -Trusted)
    if ($lines.Count -ne 1) {throw 'Provider output escaped into the Editor response'}
    $result=$lines[0] | ConvertFrom-Json
    if (!$result.ok -or $result.target -cne 'scene-pack') {throw 'Expected the host build receipt'}
    [IO.File]::WriteAllText("$provider/Build.wang",'fn main(){Panic("target failed");}')
    Assert-TargetRejected {& $tool @options -Action Build -Trusted} 'exit code'
    if (((Get-FileHash -LiteralPath $tracked).Hash -join ',') -cne $before) {throw 'Project identity, settings or scene changed'}
    'PASS custom targets, trusted Wang builds, isolated stdout, offline pinned Git install, links, credentials and invalid input'
} finally {
    $env:WANG_EXE=$oldWang
    Close-BeRunCache $lease
}
