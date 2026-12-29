#requires -Version 7.7
# Run from the checkout against a trusted, already extracted Full tree.
# The consumer uses only that tree and one disposable gameplay project.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Engine)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
$Engine=(Get-Item -LiteralPath $Engine -Force).FullName
$distribution=Get-Content -LiteralPath "$Engine/distribution.json" -Raw | ConvertFrom-Json
if ($distribution.schema -cne 'be.desktop-distribution/1' -or $distribution.profile -cne 'Full') {
    throw 'Expected an extracted BlackEngine Full desktop installation'
}

function Get-EngineSnapshot {
    foreach ($item in Get-ChildItem -LiteralPath $Engine -Force -Recurse | Sort-Object FullName) {
        if ($item.LinkType) {throw 'Expected a regular desktop distribution'}
        $path=[IO.Path]::GetRelativePath($Engine,$item.FullName)
        if ($item.PSIsContainer) { "$path/" }
        else { "$path $((Get-FileHash -LiteralPath $item.FullName).Hash)" }
    }
}

function Invoke-InstalledBuild([string]$Output,[bool]$ExpectHit) {
    $receipt=& $be modules build $project $Output high web | ConvertFrom-Json
    if($LASTEXITCODE -or !$receipt.ok -or $receipt.cacheHit -ne $ExpectHit -or
       $receipt.key -cnotmatch '^[0-9a-f]{64}$' -or $receipt.output.Replace("\","/") -cne $Output.Replace("\","/")){
        throw "Expected WBC cache hit=$ExpectHit"
    }
    return [IO.File]::ReadAllText("$Output/modules.json").Trim()
}

. "$PSScriptRoot/../editor/tools/resolve-compiler.ps1"
$compilerMirror=Split-Path (Resolve-PublishedEditorCompiler)
$fixtureGit=(Get-Command git -CommandType Application | Select-Object -First 1).Source
$before=Get-EngineSnapshot
$previous=@{}
foreach ($name in 'BLACKENGINE_BUNDLE','BLACKENGINE_PROJECT','BLACKENGINE_MIRROR','BLACKENGINE_RUNTIME_ROOT',
    'BLACKENGINE_OFFLINE','BE_WANGLIB_FORMAT','WANG_EXE','WANG_HOME','CC','TARGET_CC',
    'HOME','USERPROFILE','LOCALAPPDATA','APPDATA','XDG_CONFIG_HOME','XDG_CACHE_HOME','PATH') {
    $previous[$name]=[Environment]::GetEnvironmentVariable($name)
}
$lease=$null
try {
    [Environment]::SetEnvironmentVariable('BLACKENGINE_BUNDLE',$null)
    $lease=New-BeRunCache
    $base=$lease.FullName
    $private=[IO.Directory]::CreateDirectory("$base/Private home").FullName
    foreach ($name in $previous.Keys) { [Environment]::SetEnvironmentVariable($name,$null) }
    $env:HOME=$private
    $env:USERPROFILE=$private
    $env:APPDATA=$private
    $env:LOCALAPPDATA=$private
    $env:XDG_CONFIG_HOME=$private
    $env:XDG_CACHE_HOME=$private
    $env:BLACKENGINE_RUNTIME_ROOT="$private/Toolchains"
    $env:BLACKENGINE_OFFLINE='1'
    . "$PSScriptRoot/tests/DemoFixture.ps1"
    Copy-BeDemoFixture (Split-Path $PSScriptRoot) $Engine demo3d $fixtureGit
    $be=Join-Path $Engine (Get-BeExecutableName be)
    $null=& $be wang download --offline --mirror $compilerMirror
    $env:PATH=[IO.Directory]::CreateDirectory("$base/Empty path").FullName
    $project="$base/Demo3D 甲"
    $first="$base/Base"
    $second="$base/Candidate"
    Push-Location -LiteralPath $base
    try {
        if (Get-Command wang,git,cc,node -CommandType Application -ErrorAction SilentlyContinue) {
            throw 'Unexpected tool on consumer PATH'
        }
        $null=& $be template init demo3d $project
        if($LASTEXITCODE){throw "Native template init failed"}
        $identity=Get-Content -LiteralPath "$project/player.settings.json" -Raw | ConvertFrom-Json
        $init=& $be modules init $project | ConvertFrom-Json
        if (!$init.ok -or !$init.managed -or ![IO.File]::Exists("$project/game.modules.json")) {
            throw 'Expected a managed project after initialization'
        }
        $plan=& $be modules plan $project high web | ConvertFrom-Json
        if (!$plan.ok -or !$plan.managed -or $plan.format -cne 'be.module-plan/1' -or
            $plan.platform -cne 'web' -or $plan.level -cne 'high' -or $plan.gameplay -cne 'src/gameplay.wang') {
            throw 'Wrong module plan'
        }
        $receipt=Invoke-InstalledBuild $first $false
        $inventory=$receipt | ConvertFrom-Json
        $pack=Get-Content -LiteralPath "$first/gameplay.pack.json" -Raw | ConvertFrom-Json
        $image=[IO.File]::ReadAllBytes("$first/gameplay.wanglib")
        $digest=[Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($image))
        if ([Text.Encoding]::ASCII.GetString($image,0,8) -cne 'WANGWBC1' -or
            $pack.archive -cne 'wanglib/1' -or $pack.image.bytes -ne $image.Length -or $pack.image.sha256 -cne $digest -or
            $inventory.format -cne 'be.player-modules/1' -or $inventory.sha256 -cne $digest -or
            $inventory.platform -cne 'web' -or $inventory.target -cne 'server' -or
            $inventory.applicationId -cne $identity.applicationId -or $inventory.build -ne $identity.build -or
            !$inventory.wbcComplete -or $inventory.methods -lt 1 -or $inventory.unresolved -ne 0 -or
            $inventory.entry -cne 'src/BeGameModules_web.wang' -or 'src/project/gameplay.wang' -cnotin $inventory.compiled -or
            ($inventory.plan.files -join '|') -cne ($plan.files -join '|')) {
            throw 'The archived gameplay module, pack evidence and final inventory disagree'
        }
        $verified=& $be modules verify $first
        if ($verified -cne $receipt -or (Invoke-InstalledBuild $second $true) -cne $receipt) {
            throw 'Verified or reused inventory differs from the initial build'
        }
        $check=& $be modules check-update $first $second | ConvertFrom-Json
        if (!$check.ok -or !$check.compatibilityOnly -or $check.installed -or $check.base -cne $digest -or
            $check.candidate -cne $digest -or $check.baseInventory -cne $inventory.inventorySha256 -or
            $check.candidateInventory -cne $inventory.inventorySha256) {
            throw 'Expected compatibility evidence for both complete inventories'
        }
        # Break only the disposable candidate. A tool startup error must not count as a refusal.
        [IO.File]::WriteAllText("$second/modules.json",'{}')
        $rejected=& $be modules check-update $first $second |ConvertFrom-Json
        if(!$LASTEXITCODE -or $rejected.ok -or $rejected.error -cne 'candidate: inventory identity or platform mismatch'){
            throw "Unexpected result for missing module identity: $($rejected.error)"
        }
    } finally { Pop-Location }
    if (Compare-Object -ReferenceObject $before -DifferenceObject @(Get-EngineSnapshot) -CaseSensitive) {
        throw 'The installed engine changed during the consumer test'
    }
    [ordered]@{
        ok=$true;target=$distribution.target;platform='web';offline=$true;consumerPath='empty'
        magic='WANGWBC1';bytes=$image.Length;sha256=$digest;modules=$inventory.compiled.Count
        methods=$inventory.methods;unresolved=$inventory.unresolved;cacheHit=$true
        compatible=$true;badCandidateRejected=$true;installationUnchanged=$true
    } | ConvertTo-Json -Compress
} finally {
    foreach ($name in $previous.Keys) { [Environment]::SetEnvironmentVariable($name,$previous[$name]) }
    if ($lease) { Close-BeRunCache $lease }
}
