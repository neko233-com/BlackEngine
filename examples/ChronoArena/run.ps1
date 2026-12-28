#requires -Version 7.7
[CmdletBinding()]
param(
    [ValidateSet('play','smoke','bench','build','acceptance','candidate','dodge-proof','strike-proof','combo-proof','skill-proof','arm-proof','glb-proof','glb-bench','skill-keys','menu-proof','preview-combat','import-combat','probe','enemy-probe','record','replay','rig-proof','counter-proof','budget-profile','budget-input','budget-ab','budget-proof','melee','melee-proof','melee-proof-b','melee-ab','stress','pressure-proof','input-profile','input-profile-single','pad-replay','focus-probe','chain','hud-ab','shared','demo3d','demo3d-proof','demo3d-quality','demo3d-character','demo3d-character-proof')][string]$Mode = 'play',
    [switch]$Rigged,
    [switch]$Counter,
    [switch]$SeparatePasses,
    [ValidateRange(3,96)][int]$Enemies = 24,
    [ValidateRange(4,24)][int]$Rounds = 12,
    [ValidateSet(0,50)][int]$Flash = 0,
    [switch]$Prepare,
    [switch]$KeepCandidate,
    [string]$Batch,
    [string]$ExpectedIndexSha256,
    [ValidateRange(10,86400)][int]$Seconds = 600
)
$ErrorActionPreference = 'Stop'
$engine = Join-Path $PSScriptRoot '../..'
. (Join-Path $engine 'scripts/guard.ps1')
. (Join-Path $engine 'tools/resolve-gui.ps1')
$library = Join-Path $engine 'tools/asset-library.ps1'
$wang = Get-Wang
$combatMode = $Mode -in 'preview-combat','import-combat'
$candidateMode = $Mode -in 'candidate','dodge-proof','strike-proof','combo-proof','skill-proof'
if ($KeepCandidate -and !$candidateMode) { throw '-KeepCandidate requires a local player candidate mode.' }
if ($SeparatePasses -and $Mode -ne 'glb-bench') { throw '-SeparatePasses requires glb-bench.' }
if (($candidateMode -or $Mode -eq 'menu-proof') -and $Prepare) { throw 'Candidate and menu proof require the existing verified GUI cache.' }
if ($Rigged -and $Mode -notin 'play','replay','stress') { throw '-Rigged applies to play, replay or stress only.' }
if ($Counter -and ($Rigged -or $Mode -notin 'play','replay','rig-proof','stress')) { throw '-Counter includes rigging. Use it alone with play, replay, rig-proof or stress.' }
if ($Mode -ne 'stress' -and ($PSBoundParameters.ContainsKey('Enemies') -or
    $PSBoundParameters.ContainsKey('Rounds') -or $PSBoundParameters.ContainsKey('Flash'))) {
    throw 'Use -Mode stress for -Enemies, -Rounds and -Flash.'
}
$hasBatch = $PSBoundParameters.ContainsKey('Batch')
$hasExpected = $PSBoundParameters.ContainsKey('ExpectedIndexSha256')
if ($hasBatch -and (!$combatMode -or !$Batch)) { throw 'Supply a nonempty -Batch for preview-combat or import-combat.' }
if ($hasExpected -and ($Mode -ne 'import-combat' -or $ExpectedIndexSha256 -cnotmatch '\A[0-9a-f]{64}\z')) {
    throw 'ExpectedIndexSha256 requires import-combat and the lowercase SHA-256 from preview-combat.'
}

function Import-ArenaCharacter([string]$Destination) {
    & $library -Action import -Package $PSScriptRoot -Group character -Project $Destination -RequireGuid
}

function Invoke-CombatEdits([string]$Directory, [string]$Edits) {
    Push-Location $Directory
    try {
        $line = Invoke-BeProcess $wang @('run',"$engine/src/AgentCli.wang",'--','batch',$Edits) 60
        $results = ConvertFrom-Json -InputObject $line -NoEnumerate
        if ($results -isnot [array] -or !$results.Count) { throw "Invalid combat batch result: $line" }
        foreach ($item in $results) {
            if ($item.ok -ne $true) { throw "Combat edit rejected: $line" }
        }
    } finally { Pop-Location }
}

function Copy-CombatSources([string]$Destination, [string]$SourceRoot = $PSScriptRoot) {
    # Only copy data resolved from the verified GUID catalog.
    $null = & $library -Action verify -Package $SourceRoot -Group combat -RequireGuid
    $paths = @('wang.toml','wang.assets.json','blackengine.project.json','assets/combat.catalog.json','assets/combat.catalog.json.meta')
    $rows = Get-Content "$SourceRoot/assets/combat.catalog.json" -Raw | ConvertFrom-Json
    foreach ($row in $rows) {
        $source = & "$engine/tools/asset-guid.ps1" -Action resolve -Project $SourceRoot -Source $row.file.Substring(5) | ConvertFrom-Json
        $paths += $source.path, "$($source.path).meta"
    }
    foreach ($path in $paths) {
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName("$Destination/$path"))
        [IO.File]::Copy("$SourceRoot/$path","$Destination/$path")
    }
    return $paths
}

function Get-CombatPreview([string]$SourceRoot = $PSScriptRoot, [string]$Edits = $Batch,
                           [string]$Expected = $ExpectedIndexSha256, [switch]$Apply) {
    # Run the same importer against a leased directory, never the live index.
    $lease = New-BeRunCache
    try {
        $candidate = $lease.FullName
        [void][IO.Directory]::CreateDirectory("$candidate/assets")
        Copy-Item -LiteralPath "$PSScriptRoot/blackengine.project.json" -Destination $candidate
        $package = $SourceRoot
        $before = @{}
        if ($Edits) {
            $plan = ConvertFrom-Json -InputObject $Edits -NoEnumerate
            if ($plan -isnot [array] -or !$plan.Count) { throw 'Expected a nonempty data.set-int batch.' }
            foreach ($step in $plan) {
                if ($step.tool -cne 'data.set-int' -or $step.args.catalog -cne 'assets/combat.catalog.json') {
                    throw 'Only data.set-int edits pinned to assets/combat.catalog.json are accepted.'
                }
            }
            $package = "$candidate/draft"
            foreach ($path in (Copy-CombatSources $package $SourceRoot)) {
                $before[$path] = Get-BeSha256File "$package/$path"
            }
            Invoke-CombatEdits $package $Edits
        }
        $null = & $library -Action import -Package $package -Group combat -Project $candidate -RequireGuid
        $index = "$candidate/assets/libraries/chrono-arena/combat.tsv"
        $hash = Get-BeSha256File $index
        Push-Location $candidate
        try {
            $review = Invoke-BeProcess $wang @('run',"$PSScriptRoot/tools/PreviewCombat.wang") 45 | ConvertFrom-Json
        } finally { Pop-Location }
        if ($review.ok -ne $true) { throw "Combat preview rejected: $($review.error)" }
        if ((Get-BeSha256File $index) -cne $hash) { throw 'Combat index changed during preview.' }
        if ($Expected -and $Expected -cne $hash) { throw 'Combat preview is stale. Preview the batch again.' }
        if ($Edits -and $Apply) {
            foreach ($path in $before.Keys) {
                if ((Get-BeSha256File "$SourceRoot/$path") -cne $before[$path]) { throw "Source changed during preview: $path" }
            }
            Invoke-CombatEdits $SourceRoot $Edits
        }
        $review | Add-Member -NotePropertyName indexSha256 -NotePropertyValue $hash
        return $review
    } finally { Close-BeRunCache $lease }
}

function Import-Combat([string]$Stage, [string]$SourceRoot = $PSScriptRoot, [string]$Edits = $Batch,
                       [string]$Expected = $ExpectedIndexSha256) {
    $review = Get-CombatPreview $SourceRoot $Edits $Expected -Apply
    & $library -Action import -Package $SourceRoot -Group combat -Project $Stage -RequireGuid -ExpectedIndexSha256 $review.indexSha256
}

if ($combatMode) {
    if ($Prepare) { throw 'Use -Mode build -Prepare before importing combat data.' }
    $stage = Join-Path $PSScriptRoot 'build/bin'
    if ($Mode -eq 'import-combat' -and !(Test-Path -LiteralPath "$stage/blackengine.project.json" -PathType Leaf)) {
        throw 'Missing ChronoArena stage. Run -Mode build first.'
    }
    if ($Mode -eq 'preview-combat') { Get-CombatPreview | ConvertTo-Json -Compress; return }
    Import-Combat $stage
    return
}
if ($Mode -eq 'shared') {
    # No GUI setup or project dependency substitution. Propagate failed tests.
    $source = Join-Path $PSScriptRoot 'tests/SharedReference.test.wang'
    $test = @('test',$source,'--strict','-j','1','-v')
    Invoke-BeProcess $wang @('check',$source) 45
    Invoke-BeProcess $wang $test 60
    Invoke-BeProcess $wang ($test + '--native') 60
    return
}

function Build-ArenaPlayer([string]$Entry, [string]$Output) {
    Invoke-BeProcess $wang @('build-bin',$Entry,'--backend','native','--no-plugins','-o',$Output) 180
}

function Assert-ArenaMissing([string]$Exe, [string]$Message) {
    # Startup must reject incomplete content before opening a window.
    $lines = [Collections.Generic.List[string]]::new()
    try { Invoke-BeProcess $Exe @('--enemy-probe') 15 | ForEach-Object { $lines.Add($_) } }
    catch {
        if ($_.Exception.Message -notlike '*failed with exit code 1' -or $lines -like 'wang-gui OpenGL:*' -or
            !($lines -join "`n").Contains($Message)) { throw }
        Write-Output "rejected: $Message"
        return
    }
    throw "Player accepted invalid content: $Message"
}

function Import-ActionTrial([string]$Directory, [string]$Stage, [string]$TrialMode) {
    # Exercise the same preview / apply flow in a private GUID source tree.
    $draft = "$Directory/source"
    $paths = Copy-CombatSources $draft
    $fixture = switch ($TrialMode) {
        'skill-proof' { 'SkillBatch' }
        'combo-proof' { 'ComboBatch' }
        'strike-proof' { 'StrikeBatch' }
        'dodge-proof' { 'DodgeLinkBatch' }
        default { throw "Unknown action trial $TrialMode" }
    }
    $edits = Get-Content "$PSScriptRoot/tests/$fixture.json" -Raw
    $before = Get-CombatPreview $draft
    $preview = Get-CombatPreview $draft $edits
    if ($TrialMode -eq 'skill-proof') {
        $field = 'pulseEveryTicks'; $target = 2; $unchanged = 'strikeOffsetTicks'
        if ($preview.activeStartTicks -ne 5 -or $preview.activeEndTicks -ne 13 -or
            $preview.notifyTicks -ne 2 -or $preview.parryTicks -ne 5 -or
            $preview.cancelOpenTicks -ne 15 -or $preview.cancelCloseTicks -ne 18 -or
            $preview.secondOffsetTicks -ne 0 -or $preview.dodgeBufferTicks -ne $before.dodgeBufferTicks) {
            throw 'Incomplete skill preview.'
        }
    } elseif ($TrialMode -eq 'combo-proof') {
        $field = 'secondOffsetTicks'; $target = 12; $unchanged = 'strikeOffsetTicks'
        if ($preview.cancelOpenTicks -ne 15 -or $preview.cancelCloseTicks -ne 18 -or
            $preview.dodgeBufferTicks -ne $before.dodgeBufferTicks) { throw 'Incomplete combo preview.' }
    } elseif ($TrialMode -eq 'strike-proof') {
        $field = 'strikeOffsetTicks'; $target = 9; $upper = 22; $id = 'player-strike'
        $unchanged = 'dodgeBufferTicks'
    } else {
        $field = 'dodgeBufferTicks'; $target = 6; $upper = 20; $id = 'dodge-link'
        $unchanged = 'strikeOffsetTicks'
    }
    if ($preview.$field -ne $target -or $preview.$unchanged -ne $before.$unchanged -or
        $preview.damage -ne $before.damage -or $preview.hitStopTicks -ne $before.hitStopTicks) {
        throw "Unexpected action preview for $field."
    }
    foreach ($path in $paths) {
        if ((Get-BeSha256File "$draft/$path") -cne (Get-BeSha256File "$PSScriptRoot/$path")) {
            throw "Preview mutated combat source: $path"
        }
    }
    $import = Import-Combat $Stage $draft $edits $preview.indexSha256 | ConvertFrom-Json
    $index = "$Stage/assets/libraries/chrono-arena/combat.tsv"
    if ((Get-BeSha256File $index) -cne $preview.indexSha256) { throw 'Preview and applied index differ.' }
    Write-Host "action_import field=$field before=$($before.$field) after=$target index=$($preview.indexSha256)"

    $saved = @{}
    foreach ($file in (Get-ChildItem $draft,"$Stage/assets" -Recurse -File -Force)) {
        $saved[$file.FullName] = Get-BeSha256File $file.FullName
    }
    # A valid edit preceding an invalid window must not leak into either tree.
    $plan = @(Get-Content "$PSScriptRoot/tests/CombatBatch.json" -Raw | ConvertFrom-Json) + @($edits | ConvertFrom-Json)
    if ($TrialMode -eq 'skill-proof') {
        # Reversed range, missing terminal pulse, late cue, overlapping cancel, invalid parry.
        $cases = @(@(-7,'14'),@(-5,'3'),@(-4,'6'),@(-3,'13'),@(-1,'0'))
        $expected = 'Combat preview rejected: combat/player-strike invalid skill timeline'
    } elseif ($TrialMode -eq 'combo-proof') {
        $cases = @(@(-3,'6'),@(-2,'12'),@(-1,'14'),@(-1,'24'))
        $expected = 'Combat preview rejected: combat/player-strike invalid hit order or cancel window'
    } else {
        $cases = @(@(-1,'0'),@(-1,([string]($upper+1))))
        $expected = "Combat preview rejected: combat/$id $field outside 1..$upper"
    }
    foreach ($case in $cases) {
        $argsToEdit = $plan[$case[0]].args
        $priorValue = $argsToEdit.value
        $argsToEdit.value = $case[1]
        $invalid = ConvertTo-Json -InputObject $plan -Depth 6 -Compress
        $argsToEdit.value = $priorValue
        try {
            $null = Import-Combat $Stage $draft $invalid
            throw "Accepted invalid $($argsToEdit.field) $($case[1])"
        } catch {
            if ($_.Exception.Message -cne $expected) { throw }
            Write-Host "rejected $($argsToEdit.field)=$($case[1]) $($_.Exception.Message)"
        }
        $files = @(Get-ChildItem $draft,"$Stage/assets" -Recurse -File -Force)
        if ($files.Count -ne $saved.Count) { throw 'Rejected edit changed the combat file set.' }
        foreach ($file in $files) {
            if ((Get-BeSha256File $file.FullName) -cne $saved[$file.FullName]) {
                throw "Rejected edit changed $($file.FullName)"
            }
        }
    }
    Write-Host "action_rollback field=$field unchanged_files=$($saved.Count)"
    return [pscustomobject]@{ Import=$import; Preview=$preview }
}

function Invoke-ArenaCandidate {
    if (!$IsMacOS) { throw 'The local ChronoArena candidate requires the AppKit host.' }
    if ($env:WANG_SANDBOX) { throw 'Candidate needs a new local content root. Existing WANG_SANDBOX left unchanged.' }
    $lease = New-BeRunCache
    $oldHome = $env:WANG_HOME
    $oldExe = $env:WANG_EXE
    $oldRoot = $env:WANG_SANDBOX
    try {
        $dir = $lease.FullName
        $project = Join-Path $dir 'import'
        $runtime = Join-Path $dir '夕照决斗 Player'
        $empty = Join-Path $dir 'empty'
        foreach ($folder in "$project/assets",$runtime,$empty,"$dir/empty-home") {
            [void][IO.Directory]::CreateDirectory($folder)
        }
        $entry = 'src/main.wang'
        Invoke-BeProcess $wang @('check',$entry) 60
        $built = Invoke-BeBuildBin -Wang $wang -Entry $entry -Root $PSScriptRoot -OutDir "$dir/compiler" -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 180
        Copy-Item -LiteralPath 'blackengine.project.json' -Destination $project
        $strike = $Mode -eq 'strike-proof'
        $combo = $Mode -eq 'combo-proof'
        $skill = $Mode -eq 'skill-proof'
        $trial = $Mode -ne 'candidate'
        if ($trial) {
            $action = Import-ActionTrial $dir $project $Mode
            $import = $action.Import
        }
        else { $import = Import-Combat $project | ConvertFrom-Json }
        if ($import.entries -ne 4 -or $import.objects -ne 4) { throw 'Expected four combat objects.' }
        $exe = Join-Path $runtime 'chrono-arena'
        Copy-Item -LiteralPath $built.Exe.FullName -Destination $exe
        $sha = Get-BeSha256File $exe
        $art = Join-Path $PSScriptRoot 'assets/Dusk.png'
        $modelHash = 'd365ebe31496fd4276fc688d69943b311952a35936fd266ea2e95a0fd9f65b99'
        if ((Get-BeSha256File $art) -ne '62a2379f3002b6c2f33c4dc594c917411183821cd546c5ddf3ee48f75251c702') {
            throw 'Candidate requires the original Dusk.png.'
        }
        $env:WANG_HOME = "$dir/empty-home"
        $env:WANG_EXE = $null
        Push-Location $runtime
        try {
            Assert-ArenaMissing $exe 'combat/oni missing or unreadable WAL1 index'
            Copy-Item -LiteralPath "$project/assets" -Destination $runtime -Recurse
            Assert-ArenaMissing $exe 'ChronoArena missing backdrop'
            Copy-Item -LiteralPath $art -Destination 'assets/Dusk.png'
            Assert-ArenaMissing $exe 'character/duelist missing or invalid WAL1 index'
            $null = Import-ArenaCharacter $project
            $group = 'assets/libraries/chrono-arena'
            Copy-Item -LiteralPath "$project/$group/character.tsv" -Destination $group
            Assert-ArenaMissing $exe 'character/duelist missing character object'
            $objectDir = "$group/objects/$($modelHash.Substring(0,2))"
            [void][IO.Directory]::CreateDirectory("$runtime/$objectDir")
            if (!$trial) {
                # Keep the WAL1 key, filename and length. Damage only the leased copy.
                $damaged = [IO.File]::ReadAllBytes("$project/$objectDir/$modelHash.glb")
                $damaged[-1] = $damaged[-1] -bxor 1
                [IO.File]::WriteAllBytes("$runtime/$objectDir/$modelHash.glb",$damaged)
                Assert-ArenaMissing $exe 'character/duelist object SHA-256 mismatch'
            }
            Copy-Item -LiteralPath "$project/$objectDir/$modelHash.glb" -Destination $objectDir
            if ((Get-BeSha256File "$runtime/$objectDir/$modelHash.glb") -ne $modelHash) {
                throw 'Candidate requires the reviewed original Warrior.glb.'
            }
            $files = @(Get-ChildItem -Force -Recurse -File)
            if ($files.Count -ne 9) { throw 'Unexpected files in local runtime.' }
            foreach ($file in $files) {
                $name = [IO.Path]::GetRelativePath($runtime,$file.FullName).Replace('\','/')
                if ($file.LinkType -or ($name -cnotin 'chrono-arena','assets/Dusk.png',"$objectDir/$modelHash.glb","$group/character.tsv","$group/combat.tsv" -and
                    $name -cnotmatch '^assets/libraries/chrono-arena/objects/[0-9a-f]{2}/[0-9a-f]{64}\.asset$')) {
                    throw "Unexpected runtime entry: $name"
                }
            }
            Write-Output "candidate files=$($files.Count) cached=$($built.Cached) executable_sha256=$sha"
            $expected = @{}
            foreach ($file in $files) { $expected[$file.FullName] = Get-BeSha256File $file.FullName }
            if (!$trial) { Invoke-BeProcess $exe @('--enemy-probe') 30 }
        } finally { Pop-Location }

        # Keep the caller empty. Wang and the native texture loader use
        # the same explicit content root, with no source or compiler cache.
        Push-Location $empty
        try {
            $env:WANG_SANDBOX = $runtime
            if ($skill) {
                [void][IO.Directory]::CreateDirectory("$runtime/build")
                $lines = @(Invoke-BeProcess $exe @('--skill-proof') 45)
                $lines
                $hashes = '2075449825','1916263610','1959412326'
                for ($i=0; $i -lt $hashes.Count; $i++) {
                    if (!($lines -clike "skill attempt=$i * hash=$($hashes[$i])")) {
                        throw "Skill attempt $i did not match the VM replay."
                    }
                }
                $frames = foreach ($tick in 148,152,156,168,208,218) { Get-BeSha256File "$runtime/build/skill-$tick.png" }
                if (@($frames | Sort-Object -Unique).Count -ne 6) { throw 'Repeated skill frame.' }
                Invoke-BeProcess $exe @('--counter-replay') 60
            } elseif ($combo) {
                [void][IO.Directory]::CreateDirectory("$runtime/build")
                $lines = @(Invoke-BeProcess $exe @('--combo-proof') 45)
                $lines
                foreach ($edge in '53 accepted=62 world=48','62 accepted=62 world=48','65 accepted=65 world=51','66 accepted=71 world=57') {
                    if ($lines -cnotcontains "combo press=$edge hits=2 hp=90") { throw "Missing combo evidence: $edge" }
                }
                if ((Get-BeSha256File "$runtime/build/combo-24.png") -ceq (Get-BeSha256File "$runtime/build/combo-36.png")) {
                    throw 'The two rendered contact frames are identical.'
                }
                Invoke-BeProcess $exe @('--counter-replay') 60
            } elseif ($trial) {
                $lines = @(Invoke-BeProcess $exe @('--dodge-proof') 30)
                $lines
                # The other field may already be authored in a previous edit.
                $window = $action.Preview.dodgeBufferTicks
                $offset = $action.Preview.strikeOffsetTicks
                if ($strike) {
                    $peak = 'strike_event offset=9 world=26 hits=1 hp=105 stop=7 trail=peak'
                    $cuts = if ($window -ge 17) { 2 } else { 1 }
                    if (@($lines -ceq $peak).Count -ne $cuts -or
                        $lines -cnotcontains "dodge_link window=$window press=18 landing=17 rising=false attack26=16") {
                        throw "Expected $cuts retimed rising cuts and one unlinked slash."
                    }
                } else {
                    $contact = 17+$offset
                    foreach ($case in "11 landing=17 rising=false attack$contact=0","12 landing=17 rising=true attack$contact=$(24-$offset)","18 landing=17 rising=false attack$contact=$(25-$offset)") {
                        if ($lines -cnotcontains "dodge_link window=6 press=$case") { throw "Missing dodge evidence: $case" }
                    }
                }
                Invoke-BeProcess $exe @('--counter-replay') 60
            } else { Invoke-BeProcess $exe @('--verify-player') 60 }
            if ((Get-ChildItem -Force) -or (Get-ChildItem "$dir/empty-home" -Force)) { throw 'Unexpected launch residue.' }
        } finally { Pop-Location }
        if ($skill -or $combo) { [IO.Directory]::Move("$runtime/build","$dir/captures") }
        $remaining = @(Get-ChildItem -LiteralPath $runtime -Force -Recurse -File)
        if ($remaining.Count -ne $expected.Count) { throw 'Unexpected candidate output after rehearsal.' }
        foreach ($file in $remaining) {
            if ($file.LinkType -or $expected[$file.FullName] -cne (Get-BeSha256File $file.FullName)) {
                throw "Candidate content changed during rehearsal: $($file.Name)"
            }
        }
        if ($KeepCandidate) {
            $prefix = if ($skill) { 'skill' } elseif ($combo) { 'combo-12' } elseif ($strike) { 'strike-9' } elseif ($trial) { 'dodge-6' } else { 'candidate' }
            $destination = Join-Path $PSScriptRoot "build/$prefix-$($sha.Substring(0,12))"
            $saveShots = $skill -or $combo
            if ((Test-Path -LiteralPath $destination) -or ($saveShots -and (Test-Path -LiteralPath "$destination-captures"))) {
                throw "Local candidate or its evidence already exists: $destination"
            }
            [IO.Directory]::Move($runtime,$destination)
            Write-Output "local_player=$destination"
            if ($saveShots) {
                [IO.Directory]::Move("$dir/captures","$destination-captures")
                Write-Output "local_captures=$destination-captures"
            }
        }
    } finally {
        $env:WANG_SANDBOX = $oldRoot
        $env:WANG_HOME = $oldHome
        $env:WANG_EXE = $oldExe
        Close-BeRunCache $lease
    }
}

function Build-PlayableArena([string]$Directory) {
    # Publish only the executable. Never replace the directory containing
    # the player's settings, even on a cache miss.
    return Invoke-BeBuildBin -Wang $wang -Entry "$PSScriptRoot/src/main.wang" -Root $PSScriptRoot -OutDir $Directory -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 180
}

function Invoke-MenuProof {
    if (!$IsMacOS) { throw 'Menu proof requires the AppKit host.' }
    if ($env:WANG_SANDBOX) { throw 'Menu proof requires an isolated settings directory.' }
    $lease = New-BeRunCache
    try {
        $dir = $lease.FullName
        $stage = Join-Path $dir 'player'
        [void][IO.Directory]::CreateDirectory("$stage/build")
        [void][IO.Directory]::CreateDirectory("$stage/assets")
        Copy-Item -LiteralPath 'blackengine.project.json' -Destination $stage
        Copy-Item -LiteralPath 'assets/Dusk.png' -Destination "$stage/assets"
        $null = Import-ArenaCharacter $stage
        $null = Import-Combat $stage
        $entry = 'tests/MenuProbe.wang'
        Invoke-BeProcess $wang @('check',$entry) 60
        $built = Invoke-BeBuildBin -Wang $wang -Entry $entry -Root $PSScriptRoot -OutDir "$dir/proof" -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 180
        Push-Location $stage
        try {
            foreach ($case in 'missing','loaded','invalid') {
                [IO.File]::WriteAllText("$stage/menu-case.txt",$case)
                if ($case -eq 'invalid') {
                    [IO.File]::WriteAllText("$stage/ChronoArena.settings","ChronoArena/1`nflash=bad`n")
                    $invalid = Get-BeSha256File "$stage/ChronoArena.settings"
                }
                $log = @(Invoke-BeProcess $built.Exe.FullName @() 25 | ForEach-Object { Write-Host $_; $_ })
                $log=$log -creplace '^\[BE:info\] ',''
                if ($case -ne 'invalid') {
                    $enters = @($log -cmatch '^duel_menu play tick=')
                    $returns = @($log -cmatch '^duel_menu return tick=')
                    if ($enters.Count -ne 2 -or $returns.Count -ne 2 -or
                        $returns[0] -cnotmatch '^duel_menu return tick=([1-9][0-9]*) flash=50 attack=[1-9][0-9]*$') {
                        throw "Expected a running attack before returning to the menu: $case"
                    }
                    $paused = [long]$Matches[1]
                    if ($enters[1] -cne "duel_menu play tick=$paused flash=50" -or
                        $returns[1] -cnotmatch '^duel_menu return tick=([0-9]+) flash=50 ' -or [long]$Matches[1] -le $paused) {
                        throw "Duel did not resume from its paused tick: $case"
                    }
                    $writes = @($log -cmatch '^player_settings ') -join ','
                    $expected = 'player_settings flash=50 status=saved'
                    if ($case -eq 'loaded') { $expected = "player_settings flash=0 status=saved,$expected" }
                    if ($writes -cne $expected) { throw "Unexpected player settings writes: $writes" }
                }
                if ($case -eq 'loaded') {
                    $saved = Get-BeSha256File "$stage/ChronoArena.settings"
                    Invoke-BeProcess $wang @('check',"$PSScriptRoot/src/main.wang") 60
                    $ordinary = Build-PlayableArena $stage
                    $tape = @(Invoke-BeProcess $ordinary.Exe.FullName @('--counter-replay') 45)
                    $tape
                    if (($tape -join "`n") -notmatch 'tick=480 .*hash=28441775 dropped=0' -or
                        ($tape -join "`n") -notmatch 'cancel_replay trace=1367817846 ' -or
                        ($tape -cmatch '^(?:\[BE:info\] )?duel_menu ') -or (Get-BeSha256File "$stage/ChronoArena.settings") -cne $saved) {
                        throw 'Stored flash setting leaked into replay or changed during rebuild.'
                    }
                }
                if ($case -eq 'invalid' -and (Get-BeSha256File "$stage/ChronoArena.settings") -cne $invalid) {
                    throw 'Corrupt player preference changed during load.'
                }
            }
            Copy-Item -LiteralPath "$stage/build/menu-loaded.png" -Destination "$PSScriptRoot/build/menu-loaded.png"
        } finally { Pop-Location }
    } finally { Close-BeRunCache $lease }
}

function Invoke-FocusProbe([string]$Directory) {
    if (!$IsMacOS) { throw 'FocusProbe requires macOS AppKit' }
    # Never link event injection into the regular player. All captures and
    # the second executable belong to this probe's working directory.
    [void][IO.Directory]::CreateDirectory("$Directory/build")
    [void][IO.Directory]::CreateDirectory("$Directory/assets")
    Copy-Item 'assets/Dusk.png' -Destination "$Directory/assets"
    $null = Build-ArenaPlayer 'tests/FocusProbe.wang' "$Directory/bin"
    Push-Location $Directory
    try { Invoke-BeProcess "$Directory/bin/chrono-arena" @() 45 }
    finally { Pop-Location }
}

function Read-OutputProbe([string]$Binary, [string]$Case) {
    $lines = @(Invoke-BeProcess $Binary @("--$Case") 120 |
        Where-Object { $_.StartsWith('output_probe ') })
    if ($lines.Count -ne 1) { throw "Missing or duplicate $Case result" }
    return ($lines[0].Substring(13) | ConvertFrom-Json -AsHashtable)
}

function Invoke-ArenaOutput($Evidence, [string]$Directory) {
    if (!$IsMacOS) { throw 'Output probe requires AppKit.' }
    $target = Join-Path $Directory 'output-probe'
    $null = Build-ArenaPlayer 'tests/OutputProbe.wang' $target
    $binary = Join-Path $target 'chrono-arena'
    $lease = New-BeRunCache
    try {
        [void][IO.Directory]::CreateDirectory("$($lease.FullName)/assets")
        Copy-Item 'assets/Dusk.png' -Destination "$($lease.FullName)/assets"
        Push-Location $lease.FullName
        try {
            try { $Evidence.hostProbe = Read-OutputProbe $binary 'host' }
            catch { $Evidence.hostError = $_.Exception.Message }
            $analyze = $false
            try {
                $ff = $env:BE_FFMPEG
                if (!$ff) { $ff = Get-Command ffmpeg -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty Source }
                if ($ff) {
                    $help = Invoke-BeProcess $ff @('-hide_banner','-h','filter=photosensitivity') 10
                    if (($help -join "`n") -match 'Filter photosensitivity' -and ($help -join "`n") -match 'bypass') {
                        $Evidence.ffmpegSha256 = Get-BeSha256File $ff
                        $analyze = $true
                    }
                }
            } catch { $Evidence.analysisError = $_.Exception.Message }
            $case = if ($analyze) { 'analyze' } else { 'composite' }
            if ($analyze) { [void][IO.Directory]::CreateDirectory("$($lease.FullName)/analysis") }
            $Evidence.compositeProbe = Read-OutputProbe $binary $case
            if ($analyze) {
                foreach ($name in 'off','full') {
                    $filter = 'photosensitivity=frames=60:threshold=1:skip=1:bypass=1,metadata=mode=print:file=-'
                    $meta = Invoke-BeProcess $ff @('-nostdin','-hide_banner','-v','error','-f','image2',
                        '-vcodec','rawvideo','-pixel_format','rgba','-video_size','1280x720','-framerate','60',
                        '-start_number','0','-i',"analysis/$name-%d.rgba",'-vf',$filter,'-f','null','-') 60
                    [IO.File]::WriteAllLines("$Directory/$name.metrics",[string[]]$meta)
                }
            }
        } finally { Pop-Location }
    } finally { Close-BeRunCache $lease }
}

function Invoke-ArenaAcceptance([string]$GuiRoot) {
    # Guard and stage only. Wang classifies the evidence, including failures.
    $lease = New-BeRunCache
    try {
        $dir = $lease.FullName
        $stage = "$dir/bin"
        $evidence = [ordered]@{
            guiSlot = Split-Path $GuiRoot -Leaf
            compilerSha256 = Get-BeSha256File $wang
            lockSha256 = Get-BeSha256File "$PSScriptRoot/wang.lock"
            checkOk = $false
            buildOk = $false
        }
        try {
            $null = Invoke-BeProcess $wang @('check','src/main.wang') 45 -ErrorFile "$dir/strict.log"
            $evidence.checkOk = $true
        } catch { $evidence.checkError = $_.Exception.Message }
        try {
            $null = Build-ArenaPlayer 'src/main.wang' $stage
            $evidence.buildOk = $true
        } catch { $evidence.buildError = $_.Exception.Message }
        try {
            [void][IO.Directory]::CreateDirectory("$stage/assets")
            Copy-Item 'blackengine.project.json' -Destination $stage
            Copy-Item 'assets/Dusk.png' -Destination "$stage/assets"
            $null = Import-ArenaCharacter $stage
            $null = Import-Combat $stage
            $index = "$stage/assets/libraries/chrono-arena/combat.tsv"
            $evidence.before = Get-BeSha256File $index
            # Omit the second required entry only in an isolated source copy.
            $draft = "$dir/incomplete"
            $null = Copy-CombatSources $draft
            $catalog = "$draft/assets/combat.catalog.json"
            $rows = Get-Content $catalog -Raw | ConvertFrom-Json
            [IO.File]::WriteAllText($catalog,(ConvertTo-Json -InputObject @($rows | Where-Object id -ne 'oni-impact') -Compress))
            try { $null = Import-Combat $stage $draft }
            catch { $evidence.rejection = $_.Exception.Message }
            $evidence.after = Get-BeSha256File $index
        } catch { $evidence.contentError = $_.Exception.Message }
        if ($evidence.buildOk) {
            $exe = Join-Path $stage $(if ($IsWindows) { 'chrono-arena.exe' } else { 'chrono-arena' })
            Push-Location $stage
            try {
                foreach ($case in 'enemy-probe','replay') {
                    try { $evidence[$case] = (Invoke-BeProcess $exe @("--$case") 30) -join "`n" }
                    catch { $evidence["$($case)Error"] = $_.Exception.Message }
                }
            } finally { Pop-Location }
        }
        try { $evidence.focusProbe = (Invoke-FocusProbe "$dir/focus") -join "`n" }
        catch { $evidence.focusError = $_.Exception.Message }
        try { Invoke-ArenaOutput $evidence $dir }
        catch { $evidence.outputError = $_.Exception.Message }
        $evidence.finalLock = Get-BeSha256File "$PSScriptRoot/wang.lock"
        $evidence.finalCompiler = Get-BeSha256File $wang
        Push-Location $dir
        try {
            $raw = $evidence | ConvertTo-Json -Depth 8 -Compress
            $line = Invoke-BeProcess $wang @('run',"$PSScriptRoot/tools/Acceptance.wang",'--',$raw) 45
            $result = $line | ConvertFrom-Json
            $line
            if ($result.automatedPassed -ne $true) { throw 'ChronoArena automated acceptance failed. See JSON above.' }
        } finally { Pop-Location }
    } finally { Close-BeRunCache $lease }
}

if ($Mode -eq 'acceptance' -and $Prepare) { throw 'Acceptance requires an existing verified GUI cache.' }
$previousHome = $env:WANG_HOME
Push-Location $PSScriptRoot
try {
    $localHome = Join-Path $PSScriptRoot 'build/wang-home'
    if ($Prepare -or (Test-Path -LiteralPath (Join-Path $localHome '.verified'))) { $env:WANG_HOME = $localHome }
    if ($Prepare) {
        [void][IO.Directory]::CreateDirectory($localHome)
        # A missing typed cache needs --update. Resolve in a temporary probe
        # so a moved tag can never rewrite this example's committed lock.
        $lease = New-BeRunCache
        try {
            $probe = $lease.FullName
            Copy-Item -LiteralPath 'wang.toml' -Destination $probe
            [void][IO.Directory]::CreateDirectory((Join-Path $probe 'src'))
            Set-Content -LiteralPath (Join-Path $probe 'src/main.wang') -Value 'fn main() {}'
            Invoke-BeProcess $wang @('get','--update',$probe) 180
            [void](Get-BeGuiRoot -Editor $PSScriptRoot)
            Set-Content -LiteralPath (Join-Path $localHome '.verified') -Value 'wang-gui'
        } finally {
            Close-BeRunCache $lease
        }
    }
    $guiRoot = Get-BeGuiRoot -Editor $PSScriptRoot
    if ($Mode -in 'demo3d-character','demo3d-character-proof') {
        if (!$IsMacOS) { throw 'Demo3D character currently requires the AppKit input host.' }
        $source=Join-Path $engine 'build/UnityChan-Art'
        if (!(Test-Path -LiteralPath "$source/report.json" -PathType Leaf)) {
            throw 'Stage your local package with be art stage FILE unitychan ./build/UnityChan-Art from the engine root.'
        }
        $lease=New-BeRunCache
        try {
            $dir=$lease.FullName
            [void][IO.Directory]::CreateDirectory("$PSScriptRoot/build")
            foreach ($sub in 'build','assets','art/sources','art/assets') {
                [void][IO.Directory]::CreateDirectory("$dir/$sub")
            }
            Copy-Item -LiteralPath 'assets/Dusk.png' -Destination "$dir/assets"
            Copy-Item -LiteralPath "$source/report.json" -Destination "$dir/art"
            foreach ($sub in 'sources','assets') {
                $filter=if ($sub -eq 'sources') {'*.fbx'} else {'*.png'}
                Get-ChildItem -LiteralPath "$source/$sub" -File -Filter $filter |
                    Where-Object { !$_.LinkType -and $_.Name -cmatch '^u[0-9a-f]{32}\.(png|fbx)$' } |
                    Copy-Item -Destination "$dir/art/$sub"
            }
            $entry='src/OrbitPlayer.wang'
            Invoke-BeProcess $wang @('check',$entry) 80
            $player=(Invoke-BeBuildBin -Wang $wang -Entry $entry -Root $PSScriptRoot -OutDir "$dir/bin" -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 180).Exe.FullName
            Push-Location $dir
            try {
                if ($Mode -eq 'demo3d-character') {
                    Invoke-BeProcess $player @('--character') $Seconds
                    return
                }
                Invoke-BeProcess $player @('--character-smoke') 60
            } finally { Pop-Location }
            $test='tests/CharacterProof.wang'
            Invoke-BeProcess $wang @('check',$test) 80
            $proof=(Invoke-BeBuildBin -Wang $wang -Entry $test -Root $PSScriptRoot -OutDir "$dir/proof" -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 180).Exe.FullName
            Push-Location $dir
            try {
                foreach ($width in '1280','3840') {
                    Invoke-BeProcess $proof @('art',$width) 135
                    Get-ChildItem -LiteralPath "$dir/build" -File -Filter "actor-$width-*.png" |
                        Copy-Item -Destination "$PSScriptRoot/build"
                }
            } finally { Pop-Location }
        } finally { Close-BeRunCache $lease }
        return
    }
    if ($Mode -in 'rig-proof','counter-proof','budget-profile','budget-input','budget-ab','budget-proof' -or (($Rigged -or $Counter) -and $Mode -in 'replay','stress')) {
        if (!$IsMacOS) { throw 'Rig comparison requires macOS AppKit.' }
        $lease = New-BeRunCache
        try {
            [void][IO.Directory]::CreateDirectory((Join-Path $PSScriptRoot 'build'))
            $target = Join-Path $lease.FullName 'rig'
            $source = switch ($Mode) {
                'rig-proof' { 'tests/RigProof.wang' }
                'counter-proof' { 'tests/CounterProof.wang' }
                'budget-proof' { 'tests/BudgetProof.wang' }
                default { 'src/main.wang' }
            }
            $options = @()
            if ($Mode -in 'budget-profile','budget-input','budget-ab') { $options = @("--$Mode") }
            elseif ($Mode -eq 'stress') {
                $variant = if ($Counter) { '--stress-counter' } else { '--stress-rig' }
                $options = @($variant,"$Enemies","$Rounds","$Flash")
            } elseif ($Counter) {
                $options += $(if ($Mode -eq 'replay') { '--counter-replay' } else { '--counter' })
            } elseif ($Mode -eq 'replay') { $options += '--rig-replay' }
            Invoke-BeProcess $wang @('check',$source) 60
            $built=Invoke-BeBuildBin -Wang $wang -Entry $source -Root $PSScriptRoot -OutDir $target -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 180
            $timeout = if ($Mode -eq 'stress') { [Math]::Min($Seconds,300) } else { 110 }
            Invoke-BeProcess $built.Exe.FullName $options $timeout
        } finally { Close-BeRunCache $lease }
        return
    }
    if ($Mode -in 'demo3d','demo3d-proof','demo3d-quality') {
        if (!$IsMacOS) { throw 'Demo3D orbit player requires the AppKit input host.' }
        # The guarded compiler and player inherit the project directory set
        # above. Arena loads assets/Dusk.png and Capture writes build/*.png.
        $lease = $null
        $phase = 'project setup'
        try {
            $required = @('src/OrbitPlayer.wang','assets/Dusk.png')
            if ($Mode -ne 'demo3d') {
                $required += 'tests/OrbitProof.wang'
                [void][IO.Directory]::CreateDirectory((Join-Path $PSScriptRoot 'build'))
            }
            foreach ($path in $required) {
                $source = Join-Path $PSScriptRoot $path
                if (!(Test-Path -LiteralPath $source -PathType Leaf)) { throw "Missing project file $source" }
            }
            $lease = New-BeRunCache
            $phase = 'build OrbitPlayer'
            $player = Join-Path $lease.FullName 'orbit'
            Build-ArenaPlayer 'src/OrbitPlayer.wang' $player
            if ($Mode -eq 'demo3d') {
                $phase = 'launch OrbitPlayer'
                Invoke-BeProcess "$player/chrono-arena" @() $Seconds
                return
            }
            $phase = 'OrbitPlayer smoke 1920x1080'
            Invoke-BeProcess "$player/chrono-arena" @('--smoke') 30
            $phase = 'build OrbitProof'
            $proof = Join-Path $lease.FullName 'proof'
            Build-ArenaPlayer 'tests/OrbitProof.wang' $proof
            $widths = if ($Mode -eq 'demo3d-quality') { '1280','3840' } else { '1280','960' }
            foreach ($width in $widths) {
                $height = if ($width -eq '3840') { 2160 } else { 720 }
                $phase = "OrbitProof ${width}x$height"
                $timeout = if ($width -eq '3840') { 120 } else { 45 }
                Invoke-BeProcess "$proof/chrono-arena" @($width) $timeout
            }
        } catch {
            throw "Demo3D mode=$Mode phase=$phase cwd=$($PWD.Path) project=$PSScriptRoot failed. $($_.Exception.Message)"
        } finally { if ($lease) { Close-BeRunCache $lease } }
        return
    }
    if ($Mode -in 'stress','pressure-proof','input-profile','input-profile-single') {
        if (!$IsMacOS) { throw "ChronoArena $Mode requires the AppKit player." }
        $lease = New-BeRunCache
        try {
            $target = Join-Path $lease.FullName 'player'
            if ($Mode -eq 'pressure-proof') {
                $test = @('test','tests/PressureEdges.test.wang','--strict','-j','1')
                Invoke-BeProcess $wang $test 90
                Invoke-BeProcess $wang ($test + '--native') 90
                Build-ArenaPlayer 'tests/PressureProof.wang' $target
                Invoke-BeProcess "$target/chrono-arena" @() ([Math]::Min($Seconds,90))
                return
            }
            Build-ArenaPlayer 'src/main.wang' $target
            if ($Mode -in 'input-profile','input-profile-single') {
                Invoke-BeProcess "$target/chrono-arena" @("--$Mode") ([Math]::Min($Seconds,90))
                return
            }
            Invoke-BeProcess "$target/chrono-arena" @('--stress',"$Enemies","$Rounds","$Flash") ([Math]::Min($Seconds,300))
        } finally { Close-BeRunCache $lease }
        return
    }
    if ($Mode -eq 'skill-keys') {
        if (!$IsMacOS) { throw 'Skill key proof requires the foreground AppKit host.' }
        if ($env:WANG_SANDBOX) { throw 'Skill key proof requires an isolated content root.' }
        $lease = New-BeRunCache
        try {
            $stage = Join-Path $lease.FullName 'player'
            [void][IO.Directory]::CreateDirectory("$stage/build")
            [void][IO.Directory]::CreateDirectory("$stage/assets")
            Copy-Item 'blackengine.project.json' -Destination $stage
            Copy-Item 'assets/Dusk.png' -Destination "$stage/assets"
            $null = Import-ArenaCharacter $stage
            $null = Import-Combat $stage
            $entry = 'tests/SkillKeys.wang'
            Invoke-BeProcess $wang @('check',$entry) 60
            $built = Invoke-BeBuildBin -Wang $wang -Entry $entry -Root $PSScriptRoot -OutDir "$($lease.FullName)/proof" -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 180
            Push-Location $stage
            try {
                $shots = @()
                foreach ($case in 'default','swapped') {
                    if ($case -eq 'swapped') { Copy-Item "$PSScriptRoot/controls.example.json" 'controls.json' }
                    Invoke-BeProcess $built.Exe.FullName @() 30
                    $shots += Get-BeSha256File "$stage/build/actions-pad.png"
                    Copy-Item "$stage/build/actions-pad.png" "$PSScriptRoot/build/actions-pad-$case.png"
                }
                if ($shots[0] -ceq $shots[1]) { throw 'The remapped HUD did not change.' }
            } finally { Pop-Location }
        } finally { Close-BeRunCache $lease }
        return
    }
    if ($Mode -eq 'menu-proof') { Invoke-MenuProof; return }
    if ($candidateMode) { Invoke-ArenaCandidate; return }
    if ($Mode -eq 'acceptance') { Invoke-ArenaAcceptance $guiRoot; return }
    if ($Mode -eq 'focus-probe') {
        Invoke-FocusProbe "$PSScriptRoot/build/focus-probe"
        return
    }
    if ($Mode -eq 'pad-replay') {
        $test = @('test','tests/PadReplay.test.wang','--strict','-j','1','-v')
        Invoke-BeProcess $wang $test 90
        Invoke-BeProcess $wang ($test + '--native') 90
        return
    }
    $entry = 'src/main.wang'
    $out = 'build/bin'
    if ($Mode -eq 'chain') {
        if (-not $IsMacOS) { throw 'ChainProbe requires macOS AppKit' }
        $test = @('test','tests/Chain.test.wang','--strict','-j','1','-v')
        Invoke-BeProcess $wang $test 90
        Invoke-BeProcess $wang ($test + '--native') 90
        $entry = 'tests/ChainProbe.wang'
        $out = 'build/chain'
    } elseif ($Mode -eq 'hud-ab') {
        if (-not $IsMacOS) { throw 'HudAB requires macOS AppKit' }
        $entry = 'tests/HudAB.wang'
        $out = 'build/hud-ab'
    }
    $useContent = $Mode -in 'build','play','probe','enemy-probe','arm-proof','glb-proof','glb-bench'
    if ($useContent) {
        $review = Get-CombatPreview
        # Reject broken bindings before touching the last working player.
        $null = & $library -Action verify -Package $PSScriptRoot -Group character -RequireGuid
    }
    if ($entry -eq 'src/main.wang') {
        $null = Build-PlayableArena (Join-Path $PSScriptRoot $out)
    } else { Build-ArenaPlayer $entry $out }
    if ($useContent) {
        $stage = Join-Path $PSScriptRoot $out
        [void][IO.Directory]::CreateDirectory("$stage/assets")
        Copy-Item -LiteralPath 'blackengine.project.json' -Destination $stage
        & $library -Action import -Package $PSScriptRoot -Group combat -Project $stage -RequireGuid -ExpectedIndexSha256 $review.indexSha256
        Copy-Item -LiteralPath 'assets/Dusk.png' -Destination "$stage/assets"
        Import-ArenaCharacter $stage
    }
    if ($Mode -eq 'build') { return }
    $name = if ($IsWindows) { 'chrono-arena.exe' } else { 'chrono-arena' }
    $exe = Join-Path $PSScriptRoot "$out/$name"
    $argv = @()
    if ($Mode -notin 'play','chain','hud-ab') { $argv = @("--$Mode") }
    if ($Rigged) { $argv = @('--rig') }
    if ($Counter) { $argv = @('--counter') }
    if ($SeparatePasses) { $argv = @('--glb-bench-separate') }
    if ($Mode -ne 'play') { $Seconds = [Math]::Min($Seconds, 90) }
    if ($useContent) {
        if ($Mode -in 'probe','arm-proof','glb-proof') { [void][IO.Directory]::CreateDirectory("$stage/build") }
        Push-Location $stage
        try { Invoke-BeProcess $exe $argv $Seconds } finally { Pop-Location }
        if ($Mode -eq 'probe') { Copy-Item -LiteralPath "$stage/build/native.png" -Destination 'build/native.png' }
        if ($Mode -eq 'glb-proof') {
            foreach ($tick in 32,34,36,54,68,92,154,168,'standard','overlap') {
                Move-Item -LiteralPath "$stage/build/body-$tick.png" -Destination "build/body-$tick.png" -Force
            }
        }
        if ($Mode -eq 'arm-proof') {
            foreach ($tick in 32,36,40,52) { Move-Item -LiteralPath "$stage/build/arm-$tick.png" -Destination "build/arm-$tick.png" -Force }
        }
    } else {
        Invoke-BeProcess $exe $argv $Seconds
    }
} finally {
    $env:WANG_HOME = $previousHome
    Pop-Location
}
