# be — BlackEngine one-stop local CLI (no CI, no MSVC required for the Cranelift path).
#   be template init <demo name | git URL | ZIP URL> PROJECT [--git | --http]
#   be init PROJECT | init template [2d|3d|hd2d PROJECT] | init PROJECT --template 2d|3d|hd2d
#   be modules init PROJECT | plan PROJECT [LEVEL [PLATFORM]] | build PROJECT NEW_DIRECTORY [LEVEL [PLATFORM]]
#   be modules verify PLAYER_OR_DIR | check-update PLAYER_OR_DIR CANDIDATE_DIRECTORY
#   be package list | plan PROJECT ALIAS ... | verify PROJECT
#   be package status|enable|disable PROJECT live2d [--model assets/NAME.model3.json]
#   be spine import PROJECT FILE [--runtime wang] [--atlas PATH] [--name ID] | select PROJECT ID | inspect PROJECT | render PROJECT PNG | preview PROJECT | arena PROJECT
#   be live2d render PROJECT NEW.png | preview PROJECT | export PROJECT NEW_DIR | runtime PROJECT
#   be pm build|test|open PROJECT    standalone production planner
#   be target List|Plan|ExportConfig|Build|Install|Add|Remove -Project ABS_PATH [-Target ID] [-Trusted]
#   be build    native AOT build of src/main.wang
#   be sync | impact [src/file.wang ...] | dev [test selectors ...]
#   be test auto | name[:function] ... | tests/name.test.wang ...
#   be shader [verify|lint|sources|probe] [-RequireGpu]   2D shader suite / diagnostics (host-routed)
#   be hot [-IncludeLive] [-IncludeSchema] [-Project P]   local signed hot-update verification loop
#   be unit tab_strip:drag_scroll,docktree:group_merge    reviewed editor units
#   be demo list | fetch NAME [http|git] [ORIGIN] | clone HTTPS_URL NEW_DIRECTORY
#   be demo reef|dungeon|pet [check|play|proof] [reef-profile.json]
#   be demo pet status|desktop|solid|shaped
#   be model check|proof|play FILE.pmx|FILE.pmd [--motion FILE.vmd]
#   be ide [open] vscode|openidea PROJECT SCRIPT EXE [LINE [COLUMN] | --diagnostic REPORT.json [INDEX]]
#   be ide tasks PROJECT SCRIPT WANG_EXE
#   be asset vfx PROJECT assets/Hit.vfxgraph.json [--event NAME] [--ticks N] [--set ID FIELD VALUE [--apply --expect SHA256]]
#   be asset live2d PROJECT assets/hero.model3.json [--sample MS]
#   be editor inspect PROJECT agent|game|scene|player|library|production|studio [--node ID]
#   be editor log [--tail 1..200] [--skip N] [--archive 1..7]
#   be editor preview PROJECT game|scene --expect REVISION --FIELD VALUE ...
#   be editor patch PROJECT game|scene --expect REVISION --FIELD VALUE ...
#   be render   run the packed binary: demo | editor | game | bench
#   be pack [plan] [msi]     portable ZIP by default, plan creates no artifacts
#   be ci plan|pack|project|verify [-Target T] [-Version V] [-Project P] [-Plan]   headless CI build (no Editor)
#   be remote serve|config|submit|request|artifact [...]   intranet remote build service / client
#   be update check|latest|<version>|rollback [version] [--dry-run]   explicit self-update / rollback
#   be sdk list|status|ensure [MACRO|all] [--dry-run]   optional sibling SDK repos (Unity-UPM style)
#   be platform list | status [desktop|android|ios] | install TARGET [--mirror DIR_OR_HTTPS] [--accept-licenses] [--simulator]
#   be player macos|windows|web|apk|aab|ios PROJECT [OUT]
#   be android plan|status|ensure | embed plan|status|build    local native Android toolchain
#   be libraries   resolve official Wang libraries from current compiler install
#   be library list PACKAGE | verify PACKAGE GROUP | import PACKAGE GROUP PROJECT | export PACKAGE NEW_DIRECTORY [RESOURCE ...]
#   be art list PATH [--filter TEXT --skip N --take N] | inspect PATH | stage PATH NAME NEW_DIRECTORY | import PATH NAME PROJECT [--select PATH_OR_ID ...] | scene PROJECT NAME ID OUTPUT | animate PROJECT NAME SKIN_ID CLIP_ID OUTPUT | pull /Game/Path.Object NAME PROJECT [PORT]
#   be asset cook PROJECT PLATFORM [GROUP] | texture PROJECT ASSET PLATFORM CODEC | ensure PROJECT | verify PROJECT | resolve PROJECT ID | refs PROJECT [ID] | pin PROJECT [ID] | rename PROJECT ASSET NAME | move PROJECT ASSET PATH [--preview | --apply --expect SHA256] | aseprite PROJECT ASSET [FRAME] | gltf PROJECT ASSET [--skinned] | mmd PROJECT ASSET [--motion assets/clip.vmd] [--textures]
#   be shots    render reference frames into build\shots
#   be serve -Project DIR | -Root DIR [-Mode feed|cdn|auto|static] [-Port 6570] | -Mount [mode:]PREFIX=DIR ...   local hot-update/CDN server
#   be cloud check | verify | run [all|game|gateway] [SERVER_ROOT]   local cloud validation service
#   be cinematic list | import LESSON PROJECT | inspect FILE [MS] | render FILE PNG [MS] | convert TABLE FILE | story FILE [SIGNAL] [TICKS] [FACT=VALUE ...]
#   be asmdef validate DIR [--platform P] [--define D,D] | prune DIR --entries a,b [--disabled x,y]
#   be agent tools|resources|resource URI|stats|call TOOL [JSON]|batch JSON|pack [text]   engine automation CLI
#   be agent data set-int assets/PATH.asset FIELD INTEGER [assets/GROUP.catalog.json]   run from the project directory
#   be cui canvas-gpu INPUT.canvas NEW.png [tick=N] [verify]    hardware UI readback
#   be preview input STEPS.tsv | be cui input STEPS.tsv    hidden Win32 text + pointer replay
#   be cui layout FILE.bel [matrix]   preview and verify a portable workspace
#   be cui panels PROJECT/Editor [STEPS.tsv] [matrix]    check panel breakpoints
#   be cui styles PROJECT/Editor [matrix]   inspect workspace and admin CSS
#   be cui docking STEPS.tsv [matrix]   full editor layout recording
#   be wang status|download|verify [--mirror HTTPS_BASE_OR_DIR] [--offline]
#   be setup [--mirror HTTPS_BASE_OR_DIR] [--jobs 1..4] [--offline] [--verify]
#   be plugin inspect|fetch URL [--tag TAG | --branch BRANCH] [--mirror URL] [--commit SHA --into DIR]
#   be plugin batch LOCK.json --into DIR [--jobs 1..4]
#   be plugin verify LOCK.json --into DIR
#   be skill list | ensure | materialize|import|update|check|verify PROJECT [--agents a,b|all] [--packs core,godot-prompter] [--skills a,b] [--dirs DIR,..] [--dry-run] [--force] [--offline] [--no-build] [--no-pull] [--check]
#   be vbuilder [ensure] [ensure flags] | spec|eval|inspect|convert|... CLI arguments
#   be doctor [--context]
#   be tween open|sample|shot|smoke    standalone native tween preview and readback
#   be status   environment + capability report
param(
    [Parameter(Position = 0)][string]$Command = "status",
    [Parameter(ValueFromRemainingArguments = $true)][string[]]$Rest = @()
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$scripts = Join-Path $root "scripts"

. "$scripts/guard.ps1"

function Invoke-BeStudio([string]$Mode) {
    if ($Mode -notin 'editor','admin','shots','smoke') { throw "Unknown studio mode: $Mode" }
    $timeout = if ($Mode -in 'shots','smoke') { 60 } else { 28800 }
    Push-Location $root
    try {
        Invoke-BeProcess (Get-Wang) @('run','src/editor/Desktop.wang','--',$Mode) $timeout
    } finally { Pop-Location }
}
switch ($Command.ToLower()) {
    "platform" {
        $options=@{Action='Status';Target='all'}
        if ($Rest.Count) {
            if ($Rest[0] -notin 'list','status','install') {throw 'be platform list | status [target] | install target'}
            if ($Rest[0] -eq 'install') {$options.Action='Install'}
            if ($Rest.Count -gt 1) {$options.Target=$Rest[1].ToLowerInvariant()}
        }
        for ($i=2;$i -lt $Rest.Count;$i++) {
            switch ($Rest[$i]) {
                '--accept-licenses' {$options.AcceptLicenses=$true}
                '--simulator' {$options.Simulator=$true}
                '--mirror' {if (++$i -ge $Rest.Count) {throw 'Expected a module directory or HTTPS mirror'}; $options.Mirror=$Rest[$i]}
                default {throw "Unknown platform option: $($Rest[$i])"}
            }
        }
        & "$root/tools/platform-setup.ps1" @options
        return
    }
    "player" {
        if ($Rest.Count -notin 2,3) {throw 'be player TARGET PROJECT [NEW_DIRECTORY]'}
        $options=@{Target=$Rest[0];Project=$Rest[1]}
        if ($Rest.Count -eq 3) {$options.OutDir=$Rest[2]}
        & "$root/tools/player-build.ps1" @options
        return
    }
    "target" {
        if (!$Rest.Count) {throw 'Usage: be target List|Plan|ExportConfig|Build|Install|Add|Remove -Project ABS_PATH [-Target ID] [-Trusted]'}
        & (Get-Process -Id $PID).Path -NoProfile -NonInteractive -File "$root/tools/build-target.ps1" -Action @Rest
        if ($LASTEXITCODE) {throw "be target failed ($LASTEXITCODE)"}
        return
    }
    "template" {
        if (!$Rest.Count -or $Rest[0] -eq 'list') {
            $list=& "$root/tools/be.ps1" demo list | ConvertFrom-Json
            ConvertTo-Json -InputObject @($list | Where-Object name -ne 'lessons') -Compress
            return
        }
        if ($Rest[0] -ne 'init') {throw 'Usage: be template init SOURCE PROJECT [--git | --http]'}
        & "$root/tools/init-template.ps1" -Tokens @($Rest | Select-Object -Skip 1)
        return
    }
    "init" {
        $cli = "$root/tools/templates.ps1"
        if (!$Rest.Count -or ($Rest.Count -eq 1 -and $Rest[0] -eq 'template')) {
            & $cli -Action Profiles
            return
        }
        if ($Rest.Count -ge 3 -and $Rest[0] -eq 'template') {
            & "$root/tools/init-template.ps1" -Tokens @($Rest | Select-Object -Skip 1)
            return
        }
        if ($Rest.Count -eq 1) {
            $destination = $Rest[0]
            $title = switch -Regex ([Globalization.CultureInfo]::CurrentUICulture.Name) {
                '^zh-(Hant|TW|HK|MO)' { '選擇專案範本'; break }
                '^zh' { '选择项目模板'; break }
                default { 'Choose a project template' }
            }
            $rows = & $cli -Action Profiles | ConvertFrom-Json
            for ($i = 0; $i -lt $rows.Count; ++$i) {
                Write-Host ("[{0}] {1}  {2}" -f ($i+1),$rows[$i].id.ToUpperInvariant(),($rows[$i].modules -join ', '))
            }
            $inputName = Read-Host $title
            if ($inputName -cmatch '^[1-3]$') { $name = $rows[[int]$inputName - 1].id }
            elseif ($inputName -in $rows.id) { $name = $inputName }
            else { throw "$title (1, 2, 3)" }
        } elseif ($Rest.Count -eq 3 -and $Rest[1] -eq '--template') {
            $name = $Rest[2]
            $destination = $Rest[0]
        } else { throw 'Usage: be init template [2d|3d|hd2d PROJECT] | be init PROJECT --template NAME' }
        & "$root/tools/init-template.ps1" -Tokens @($name,$destination)
    }
    "plugin" {
        if (![IO.File]::Exists("$root/tools/plugin.ps1")) { throw 'Downloader unavailable. Select Full or include -WithDownloader in the desktop build.' }
        . "$root/tools/plugin.ps1"
        Invoke-BePluginClient $Rest
    }
    "skill" {
        $sub = if ($Rest.Count) { $Rest[0] } else { 'list' }
        if ($sub -notin @('list', 'ensure', 'materialize', 'import', 'update', 'check', 'verify')) {
            throw 'Usage: be skill list|ensure|materialize|import|update|check|verify [PROJECT] [--agents LIST|all] [--packs LIST] [--skills LIST] [--dirs DIRS] [--dry-run] [--force] [--offline] [--no-build] [--no-pull] [--check] [--repo-dir DIR] [--repo-url URL] [--module-dir DIR] [--module-url URL]'
        }
        $action = switch ($sub) {
            'list' { 'List' }
            'ensure' { 'Ensure' }
            'materialize' { 'Materialize' }
            'import' { 'Import' }
            'update' { 'Update' }
            'check' { 'Check' }
            'verify' { 'Verify' }
        }
        $opts = @{ Action = $action }
        $takesValue = @('--agents', '--packs', '--skills', '--dirs', '--repo-dir', '--repo-url', '--branch', '--module-dir', '--module-url', '--module-branch')
        $i = 1
        while ($i -lt $Rest.Count) {
            $token = $Rest[$i]
            if ($token -eq '--offline') { $opts.Offline = $true }
            elseif ($token -eq '--no-build') { $opts.NoBuild = $true }
            elseif ($token -eq '--no-pull') { $opts.NoPull = $true }
            elseif ($token -eq '--dry-run') { $opts.DryRun = $true }
            elseif ($token -eq '--force') { $opts.Force = $true }
            elseif ($token -eq '--check') { if ($sub -eq 'update') { $opts.Action = 'Check' } else { $opts.SkipProjectCopy = $true } }
            elseif ($token -eq '--builtin') { $opts.Builtin = $true }
            elseif ($token -eq '--skip-vbuilder') { $opts.SkipVBuilderEnsure = $true }
            elseif ($token -eq '--skip-module') { $opts.SkipModuleEnsure = $true }
            elseif ($token -in $takesValue -and $i + 1 -lt $Rest.Count) {
                $i++
                $value = $Rest[$i]
                switch ($token) {
                    '--agents' { $opts.Agents = $value }
                    '--packs' { $opts.Packs = $value }
                    '--skills' { $opts.Skills = $value }
                    '--dirs' { $opts.Dirs = $value }
                    '--repo-dir' { $opts.RepoDir = $value }
                    '--repo-url' { $opts.RepoUrl = $value }
                    '--branch' { $opts.Branch = $value }
                    '--module-dir' { $opts.ModuleDir = $value }
                    '--module-url' { $opts.ModuleUrl = $value }
                    '--module-branch' { $opts.ModuleBranch = $value }
                }
            } elseif (!$token.StartsWith('-') -and $sub -in @('materialize', 'import', 'update', 'check', 'verify') -and !$opts.ContainsKey('Project')) {
                $opts.Project = $token
            } else {
                throw 'Usage: be skill list|ensure|materialize|import|update|check|verify [PROJECT] [--agents LIST|all] [--packs LIST] [--skills LIST] [--dirs DIRS] [--dry-run] [--force] [--offline] [--no-build] [--no-pull] [--check] [--repo-dir DIR] [--repo-url URL] [--module-dir DIR] [--module-url URL]'
            }
            $i++
        }
        if ($sub -in @('list', 'ensure') -and $opts.ContainsKey('Project')) { throw 'Usage: be skill list|ensure has no PROJECT argument' }
        & "$root/tools/default-skills.ps1" @opts
        if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
        return
    }
    "vbuilder" {
        # Default skill pull entry: explicit `be vbuilder ensure` (or bare `be vbuilder`) syncs and pulls.
        # Direct CLI forwarding (`be vbuilder eval ...`) reuses the checkout without a network fetch per call.
        $ensureFlags = @('--offline', '--no-build', '--no-pull', '--repo-dir', '--repo-url')
        if ($Rest.Count -eq 0 -or $Rest[0] -eq 'ensure' -or $ensureFlags -contains $Rest[0]) {
            $opts = @{}
            $start = $(if ($Rest.Count -and $Rest[0] -eq 'ensure') { 1 } else { 0 })
            $i = $start
            while ($i -lt $Rest.Count) {
                $token = $Rest[$i]
                if ($token -eq '--offline') { $opts.Offline = $true }
                elseif ($token -eq '--no-build') { $opts.NoBuild = $true }
                elseif ($token -eq '--no-pull') { $opts.NoPull = $true }
                elseif ($token -in @('--repo-dir', '--repo-url') -and $i + 1 -lt $Rest.Count) {
                    $i++
                    if ($token -eq '--repo-dir') { $opts.RepoDir = $Rest[$i] } else { $opts.RepoUrl = $Rest[$i] }
                } else { throw 'Usage: be vbuilder [ensure] [--offline] [--no-build] [--no-pull] [--repo-dir DIR] [--repo-url URL]' }
                $i++
            }
            & "$root/tools/ensure-vbuilder.ps1" @opts
            return
        }
        $json = @(& "$root/tools/ensure-vbuilder.ps1" -NoPull)
        $info = $json[-1] | ConvertFrom-Json -DateKind String
        if (!$info.binary -or !(Test-Path -LiteralPath $info.binary -PathType Leaf)) { throw 'vbuilder binary is unavailable after ensure.' }
        $timeout = $(if ($Rest[0] -eq 'gui') { 28800 } else { 600 })
        Push-Location -LiteralPath $info.repoDir
        try { Invoke-BeProcess -FilePath $info.binary -ArgumentList $Rest -TimeoutSeconds $timeout -SlotWaitSeconds 30 }
        finally { Pop-Location }
        return
    }
    { $_ -in 'wang','compiler' } {
        $usage='be wang status|download|verify [--mirror HTTPS_BASE_OR_DIR] [--offline]'
        $options=@{Action='Status'}
        if ($Rest.Count) {
            if ($Rest[0] -notin 'status','download','verify') { throw $usage }
            $options.Action=$Rest[0]
        }
        for ($i=1;$i -lt $Rest.Count;$i++) {
            if ($Rest[$i] -ceq '--offline') { $options.Offline=$true }
            elseif ($Rest[$i] -ceq '--mirror' -and $i+1 -lt $Rest.Count) { $options.Mirror=$Rest[++$i] }
            else {throw $usage}
        }
        & "$root/tools/wang-compiler.ps1" @options
        return
    }
    "setup" {
        $options=@{}
        for ($i=0;$i -lt $Rest.Count;$i++) {
            if ($Rest[$i] -ceq '--offline' -and !$options.ContainsKey('Offline')) {$options.Offline=$true}
            elseif ($Rest[$i] -ceq '--verify' -and !$options.ContainsKey('Verify')) {$options.Verify=$true}
            elseif ($Rest[$i] -ceq '--jobs' -and !$options.ContainsKey('Jobs') -and $i+1 -lt $Rest.Count -and $Rest[$i+1] -cmatch '^[1-4]$') {
                $i++
                $options.Jobs=[int]$Rest[$i]
            }
            elseif ($Rest[$i] -ceq '--mirror' -and !$options.ContainsKey('Mirror') -and $i+1 -lt $Rest.Count) {
                $i++
                if (!$Rest[$i] -or $Rest[$i].StartsWith('--')) {throw 'Expected an HTTPS or local mirror'}
                $options.Mirror=$Rest[$i]
            } else {throw 'Usage: be setup [--mirror HTTPS_BASE_OR_DIR] [--jobs 1..4] [--offline] [--verify]'}
        }
        Initialize-BeToolchain @options | ConvertTo-Json -Compress -Depth 5
    }
    "doctor" {
        if ($Rest.Count -gt 1 -or ($Rest.Count -and $Rest[0] -cne '--context')) {throw 'Usage: be doctor [--context]'}
        $options=@{Context=($Rest.Count -eq 1)}
        $app=Get-BeInstalledApp 'probe'
        if ($app) {$options.Probe=$app.path;$options.Sha256=$app.sha256}
        & "$root/tools/desktop-runtime.ps1" @options
    }
    "model" {
        if (![IO.File]::Exists("$root/tools/model-preview.ps1")) { throw 'Model Studio unavailable. Select Full or include -WithModel in the desktop build.' }
        if ($Rest.Count -notin 2,4 -or $Rest[0] -cnotin 'check','proof','play' -or
            ($Rest.Count -eq 4 -and ($Rest[2] -cne '--motion' -or !$Rest[3]))) {
            throw 'Usage: be model check|proof|play FILE.pmx|FILE.pmd [--motion FILE.vmd]'
        }
        $options=@{Mode=$Rest[0];Model=$Rest[1]}
        if ($Rest.Count -eq 4) {$options.Motion=$Rest[3]}
        & "$root/tools/model-preview.ps1" @options
    }
    "demo" {
        $sourceTool="$root/tools/demo-source.ps1"
        if ($Rest.Count -and $Rest[0] -ceq 'init') {
            & "$root/tools/init-template.ps1" -Tokens @($Rest | Select-Object -Skip 1)
            return
        }
        if ($Rest.Count -eq 1 -and $Rest[0] -ceq 'list') {
            $lock=Get-Content "$root/templates/demos.lock.json" -Raw | ConvertFrom-Json -AsHashtable
            $rows=@(foreach ($name in $lock.demos.Keys) { & $sourceTool -Name $name })
            foreach ($id in $lock.projects.Keys) {
                $rows+=[ordered]@{name=$id;revision=$lock.projects[$id].revision;repository="https://github.com/neko233-com/$($lock.projects[$id].repo).git";init="be demo init $id NEW_DIRECTORY"}
            }
            ConvertTo-Json -InputObject $rows -Compress
            return
        }
        if ($Rest.Count -ge 2 -and $Rest.Count -le 4 -and $Rest[0] -ceq 'fetch') {
            $options=@{Action='Fetch';Name=$Rest[1]}
            if ($Rest.Count -ge 3) { $options.Transport=$Rest[2] }
            if ($Rest.Count -eq 4) { $options.Origin=$Rest[3] }
            & $sourceTool @options | ConvertTo-Json -Compress
            return
        }
        if ($Rest.Count -eq 3 -and $Rest[0] -ceq 'clone') {
            if ($env:BLACKENGINE_OFFLINE -ceq '1') {throw 'Demo clone requires network access'}
            if ($Rest[1] -cnotmatch '\Ahttps://[A-Za-z0-9.-]+(:[0-9]+)?/[A-Za-z0-9._/-]+\z') {throw 'Specify an HTTPS repository URL without credentials'}
            $dest=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Rest[2])
            if ([IO.Path]::Exists($dest)) {throw 'Choose a new demo directory'}
            $git=(Get-Command git -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
            & $git -c "core.hooksPath=$dest/.git/no-hooks" clone --depth 1 --no-recurse-submodules -- $Rest[1] $dest
            if ($LASTEXITCODE) {throw 'Git demo clone failed'}
            return
        }
        $usage='Usage: be demo list | fetch NAME [http|git] [ORIGIN] | clone HTTPS_URL NEW_DIRECTORY | be demo reef|dungeon|pet [check|play|proof] [reef-profile.json] or be demo pet status|desktop|solid|shaped'
        if ($Rest.Count -lt 1 -or $Rest.Count -gt 3 -or $Rest[0] -cnotin 'reef','dungeon','pet') {throw $usage}
        $id=$Rest[0]
        $mode=if ($Rest.Count -ge 2) {$Rest[1]} else {'check'}
        $folder="$root/examples/TidalGarden";$entry='src/main.wang';$smoke='--check';$play='--hd'
        if ($id -eq 'dungeon') {$folder="$root/packages/BlackEngine-Dungeon2D/demo";$entry='main.wang';$smoke='--smoke';$play='--play'}
        if ($id -eq 'pet') {$folder="$root/packages/DesktopPetFramework/demo";$entry='main.wang';$smoke='--smoke'}
        $modes=@{check=$smoke;play=$play;proof='--proof-hd'}
        if ($id -eq 'pet') {
            $modes+=@{status='--status';desktop='--desktop';solid='--desktop-solid';shaped='--desktop-shaped'}
        }
        if ($mode -cnotin $modes.Keys) {throw $usage}
        $profile=$null
        if ($Rest.Count -eq 3) {
            if ($id -cne 'reef' -or $Rest[2] -cnotmatch '\.json$') {throw $usage}
            $profile=Resolve-BeRegularFile $Rest[2] $PWD.Path
            if (!$profile -or [IO.FileInfo]::new($profile).Length -gt 65536) {throw 'Expected a regular SRP profile up to 64 KiB'}
        }
        $run=New-BeRunCache
        try {
            $work=$run.FullName
            $native=Get-BeInstalledApp $id
            if ($native) {
                $app=[pscustomobject]@{Exe=[IO.FileInfo]::new($native.path);Cached=$false;CacheBypass='prebuilt';ElapsedMs=0;CompileMs=0;Sha256=$native.sha256}
            } else {
                $demoRoot=$root
                $installed=[bool](Get-BeInstalledBundle)
                if ($installed) { $null=& $sourceTool -Name $id -Action Require }
                $wang=Get-Wang
                if ($installed) {
                    $demoRoot="$work/source"
                    $folder=Join-Path $demoRoot ([IO.Path]::GetRelativePath($root,$folder))
                    & $sourceTool -Name $id -Action Stage -Destination $demoRoot
                }
                if (!(Resolve-BeRegularFile $entry $folder)) {throw "Missing demo entry: $folder/$entry"}
                Push-Location -LiteralPath $folder
                try {
                    $app=Invoke-BeBuildBin -Wang $wang -Root $demoRoot -Entry $entry -OutDir "$work/bin" -LockedGui:(!$installed) -RequireOwnership -SlotWaitSeconds 30 -TimeoutSeconds 300 -ExtraArgs @('--backend','native','--no-plugins')
                } finally {Pop-Location}
            }
            $parameters=@($modes[$mode])
            if ($profile) {
                [IO.File]::Copy($profile,"$work/profile.json")
                $parameters+='profile.json'
            }
            if ($mode -eq 'proof') {
                [void][IO.Directory]::CreateDirectory("$work/build")
                if ($id -ne 'reef') {$parameters+="build/$id-HD.png"}
            }
            Push-Location -LiteralPath $work
            try {
                # Reef preflights the loaded scene before creating its window.
                # Dungeon proofs replay the campaign before requesting a window.
                if ($mode -cnotin 'check','status' -and ($id -ceq 'pet' -or ($id -ceq 'dungeon' -and $mode -ceq 'play'))) {
                    Invoke-BeProcess $app.Exe.FullName @($smoke) 45 -SlotWaitSeconds 30 | Out-Null
                }
                $limit=if ($mode -cin 'check','status','proof') {90} else {28800}
                $lines=[Collections.Generic.List[string]]::new()
                try {
                    Invoke-BeProcess $app.Exe.FullName $parameters $limit -SlotWaitSeconds 30 | ForEach-Object {$lines.Add([string]$_)}
                } catch {
                    throw ($_.Exception.Message+"`n"+(($lines|Select-Object -Last 12) -join "`n"))
                }
            } finally {Pop-Location}
            $proof=@()
            if ($mode -eq 'proof') {
                $pictures=if ($id -ceq 'reef') {@('TidalGarden-HD.png','TidalGarden-Wing-HD.png','TidalGarden-Resolved-HD.png')} else {@("$id-HD.png")}
                foreach ($file in $pictures) {
                    if (!(Resolve-BeRegularFile $file "$work/build")) {throw "Missing proof: $file"}
                }
                $storage=if (Get-BeInstalledBundle) {Get-BeInstalledData} else {$root}
                $out="$storage/build/proofs/$id-$([Guid]::NewGuid().ToString('N'))"
                Test-BeCachePath "$storage/build"
                Test-BeCachePath "$storage/build/proofs"
                [void][IO.Directory]::CreateDirectory($out)
                [IO.File]::WriteAllText("$out/.be-owner","be.demo.proof/1")
                foreach ($file in $pictures) {
                    [IO.File]::Copy("$work/build/$file","$out/$file")
                    $proof+="$out/$file"
                }
            }
            [ordered]@{ok=$true;demo=$id;mode=$mode;headless=($mode -cin 'check','status');ownership=$(if(!$native){$true});prebuilt=[bool]$native
                cacheHit=$app.Cached;bypass=$app.CacheBypass;buildMs=$app.ElapsedMs;compileMs=$app.CompileMs
                sha256=$app.Sha256;report=$lines.ToArray();pictures=$proof}|ConvertTo-Json -Compress
        } finally {Close-BeRunCache $run}
    }
    "ide" {
        & "$root/tools/ide.ps1" -Tokens $Rest
    }
    "audit" {
        if(($Rest.Count -eq 3 -and $Rest[0] -ceq 'check') -or ($Rest.Count -eq 4 -and $Rest[0] -ceq 'stage')){
            $opts=@{Action=$Rest[0];Project=$Rest[1];Profile=$Rest[2]}
            if($Rest.Count -eq 4){$opts.Output=$Rest[3]}
            & "$root/tools/asset-audit.ps1" @opts
        }else{throw 'Usage: be audit check PROJECT REGION/VENDOR | stage PROJECT REGION/VENDOR NEW_DIRECTORY'}
    }
    "art" {
        $usage='Usage: be art list PATH [--filter TEXT --take N --skip N] | inspect PATH | stage PATH NAME NEW_DIRECTORY | import PATH NAME PROJECT [--select PATH_OR_ID ...] | scene PROJECT NAME ID OUTPUT | animate PROJECT NAME SKIN_ID CLIP_ID OUTPUT | pull /Game/Path.Object NAME PROJECT [PORT]'
        if(!$Rest.Count -or $Rest[0] -cnotin 'list','inspect','stage','import','pull','scene','animate'){throw $usage}
        $action=$Rest[0]
        if($action -ceq 'animate'){
            if($Rest.Count -ne 6){throw 'Usage: be art animate PROJECT NAME SKIN_ID CLIP_ID assets/NEW.glb'}
            & "$root/tools/art-instance.ps1" -Project $Rest[1] -Name $Rest[2] -Id $Rest[3] -Clip $Rest[4] -OutFile $Rest[5]
            return
        }
        if($action -ceq 'scene'){
            if($Rest.Count -ne 5){throw $usage}
            & "$root/tools/art-instance.ps1" -Project $Rest[1] -Name $Rest[2] -Id $Rest[3] -OutFile $Rest[4]
            return
        }
        $extra=@{};$selection=[Collections.Generic.List[string]]::new()
        $start=if($action -cin 'inspect','list'){2}else{4}
        if($action -ne 'pull' -and $Rest.Count -gt $start){
            for($i=$start;$i -lt $Rest.Count;$i+=2){
                if($i+1 -ge $Rest.Count){throw $usage}
                $key=$Rest[$i];$value=$Rest[$i+1]
                if($key -ceq '--select' -and $action -cne 'list'){$selection.Add($value)}
                elseif($action -ceq 'list' -and $key -cin '--filter','--skip','--take'){$extra[$key.Substring(2)]=$value}
                else{throw $usage}
            }
            $Rest=$Rest[0..($start-1)]
        }
        $name='preview'
        if($action -cin 'inspect','list'){
            if($Rest.Count -ne 2){throw $usage}
        }else{
            if($Rest.Count -ne 4 -and !($action -ceq 'pull' -and $Rest.Count -eq 5)){throw $usage}
            $name=$Rest[2]
            if($name -cnotmatch '\A[a-z][a-z0-9_-]{0,63}\z' -or $name -match '\A(con|prn|aux|nul|com[0-9]|lpt[0-9])\z'){throw 'Invalid library name'}
            $dest=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Rest[3])
            if($action -ceq 'stage' -and ([IO.Path]::Exists($dest) -or ![IO.Directory]::Exists([IO.Path]::GetDirectoryName($dest)))){
                throw 'Stage requires a new directory under an existing parent'
            }
        }
        if($action -cin 'pull','list' -or $selection.Count -or [IO.Directory]::Exists([IO.Path]::GetFullPath($Rest[1],$PWD.Path)) -or
           [IO.Path]::GetExtension($Rest[1]) -in '.uasset','.umap','.uproject','.unitypackage','.prefab','.unity','.mat','.tscn','.tres' -or
           [IO.Path]::GetFileName($Rest[1]) -ieq 'project.godot'){
            $options=@{Action=$action;Source=$Rest[1];Name=$name}
            if($action -cnotin 'inspect','list'){$options.Destination=$dest}
            if($selection.Count){$options.Selection=$selection.ToArray()}
            if($Rest.Count -eq 5){$options.Port=$Rest[4]}
            & "$root/tools/art-batch.ps1" @options @extra
            return
        }
        $item=Get-Item -LiteralPath $Rest[1] -Force
        if($item -isnot [IO.FileInfo] -or $item.LinkType -or $item.Length -lt 1 -or $item.Length -gt 128MB){
            throw 'Expected a regular art file of 1 byte to 128 MiB'
        }
        $lease=New-BeRunCache
        try {
            $dir=$lease.FullName
            [IO.File]::Copy($item.FullName,"$dir/input.bin")
            Push-Location $root
            try {
                $build=Invoke-BeBuildBin -Wang (Get-Wang) -Entry 'packages/asset-library/src/ArtImport.wang' -OutDir "$dir/bin" -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 180
            } finally { Pop-Location }
            $mode=if($action -ceq 'inspect'){'inspect'}else{'stage'}
            Push-Location $dir
            try {
                $line=Invoke-BeProcess $build.Exe.FullName @($mode,$item.Name,$name) 150
                $report=$line | ConvertFrom-Json -AsHashtable
            } finally { Pop-Location }
            if(!$report.ok){
                if($report.error -ceq 'unreal_native'){throw 'Native Unreal assets require export from Unreal Editor to GLB, PNG or WAV first'}
                throw "Art rejected $line"
            }
            if($action -ceq 'stage'){
                if($report.accepted){& "$root/tools/asset-library.ps1" -Action verify -Package "$dir/out" -Group art | Out-Null}
                [IO.Directory]::Move("$dir/out",$dest)
                $report.directory=$dest
            }elseif($action -ceq 'import'){
                if(!$report.accepted){throw 'Source files only. Use be art stage to keep them for conversion.'}
                $report.library=(& "$root/tools/asset-library.ps1" -Action import -Package "$dir/out" -Group art -Project $dest | ConvertFrom-Json -AsHashtable)
            }
            $report | ConvertTo-Json -Compress -Depth 8
        } finally { Close-BeRunCache $lease }
    }
    "modules" {
        $usage='Usage: be modules init PROJECT | plan PROJECT [LEVEL [PLATFORM]] | build PROJECT NEW_DIRECTORY [LEVEL [PLATFORM]] | verify PLAYER_OR_DIR | check-update PLAYER_OR_DIR CANDIDATE_DIR'
        if ($Rest.Count -lt 2) { throw $usage }
        $opts=@{Source=$Rest[1]}
        if ($Rest[0] -ceq 'init' -and $Rest.Count -eq 2) { $opts.Action='Init' }
        elseif ($Rest[0] -cin 'plan','build') {
            $opts.Action=$Rest[0]
            $index=2
            if ($Rest[0] -ceq 'build') {
                if ($Rest.Count -lt 3) { throw $usage }
                $opts.Out=$Rest[2]
                $index=3
            }
            if ($Rest.Count -gt $index+2) { throw $usage }
            if ($Rest.Count -gt $index) { $opts.StripLevel=$Rest[$index] }
            if ($Rest.Count -gt $index+1) { $opts.Platform=$Rest[$index+1] }
            elseif ($IsMacOS) { $opts.Platform='macos' }
            elseif ($IsWindows) { $opts.Platform='windows' }
            else { $opts.Platform='linux' }
        } elseif ($Rest[0] -ceq 'verify' -and $Rest.Count -eq 2) { $opts.Action='Verify' }
        elseif ($Rest[0] -ceq 'check-update' -and $Rest.Count -eq 3) {
            $opts.Action='CheckUpdate'
            $opts.Candidate=$Rest[2]
        } else { throw $usage }
        & "$root/tools/build-wanglib.ps1" @opts
    }
    "spine" {
        if($Rest.Count -ge 2 -and $Rest[0] -ceq 'arena'){
            $arena=@{Project=$Rest[1];SpineOnly=$true}
            if($Rest.Count -gt 2){$arena.Options=$Rest[2..($Rest.Count-1)]}
            & "$root/tools/presenter.ps1" @arena
            return
        }
        if($Rest.Count -lt 2 -or $Rest[0] -cnotin "import","select","inspect","render","preview"){throw "be spine import|select|inspect|render|preview PROJECT [input] [options]"}
        $spineOptions=@{Action=$Rest[0];Project=$Rest[1]}
        if($Rest.Count -gt 2){$spineOptions.Options=$Rest[2..($Rest.Count-1)]}
        & "$root/tools/spine.ps1" @spineOptions
        return
    }
    "live2d" {
        if($Rest.Count -ge 2 -and $Rest[0] -ceq "arena"){
            $arena=@{Project=$Rest[1]}
            if($Rest.Count -gt 2){$arena.Options=$Rest[2..($Rest.Count-1)]}
            & "$root/tools/presenter.ps1" @arena
            return
        }
        if($Rest.Count -ge 3 -and $Rest[0] -ceq 'scene'){
            & "$root/tools/live2d/scene.ps1" -Project $Rest[1] -Models $Rest[2..($Rest.Count-1)]
            return
        }
        $usage='Usage: be live2d render PROJECT NEW.png | preview PROJECT | export PROJECT NEW_DIR | runtime PROJECT [--param ID=VALUE --motion GROUP --index N --sample MS --expression NAME --weight 0..1 --size WIDTHxHEIGHT --frames N]'
        if($Rest.Count -lt 2 -or $Rest[0] -cnotin 'render','preview','export','runtime'){throw $usage}
        $opts=@{Action=$Rest[0];Project=$Rest[1]}
        $start=2
        if($Rest[0] -cin 'render','export'){
            if($Rest.Count -lt 3){throw $usage}
            $opts.Output=$Rest[2];$start=3
        }
        if($Rest.Count -gt $start){
            if($Rest[0] -ceq 'runtime'){throw $usage}
            $opts.Options=@($Rest[$start..($Rest.Count-1)])
        }
        & "$root/tools/live2d-native.ps1" @opts
        return
    }
    "package" {
        if($Rest.Count -and $Rest[0] -cin 'enable','disable','status'){
            if($Rest.Count -notin 3,5 -or $Rest[2] -cne 'live2d' -or
               ($Rest.Count -eq 5 -and ($Rest[0] -cne 'enable' -or $Rest[3] -cne '--model'))){
                throw 'Usage: be package status|enable|disable PROJECT live2d [--model assets/NAME.model3.json]'
            }
            $opt=@{Action=$Rest[0];Project=$Rest[1]}
            if($Rest.Count -eq 5){$opt.Model=$Rest[4]}
            & "$root/tools/live2d-package.ps1" @opt
            return
        }
        if (!$Rest.Count -or !(($Rest[0] -ceq 'list' -and $Rest.Count -eq 1) -or
            ($Rest[0] -ceq 'verify' -and $Rest.Count -eq 2) -or ($Rest[0] -ceq 'plan' -and $Rest.Count -ge 3))) {
            throw 'Usage: be package list | plan PROJECT ALIAS ... | verify PROJECT'
        }
        if ($Rest.Count -gt 1) { $Rest[1]=[IO.Path]::GetFullPath($Rest[1],(Get-Location).Path) }
        $packageRoot=$root
        $portable=$false
        if($Rest.Count -gt 1){
            $rel=[IO.Path]::GetRelativePath($root,$Rest[1]).Replace('\','/')
            $outside=$rel.StartsWith('../') -or [IO.Path]::IsPathRooted($rel)
            if([IO.File]::Exists("$($Rest[1])/vendor/BlackEngine-Live2D/be-live2d.json")){
                $null=& "$root/tools/live2d-package.ps1" -Project $Rest[1] -Action resolve
                $portable=$outside
            }
            if($outside -and $Rest.Count -eq 3 -and $Rest[2] -ceq 'live2d'){$portable=$true}
        }
        if ((Get-BeInstalledBundle) -or [IO.File]::Exists("$root/distribution.json")) {
            $app=Get-BeInstalledApp 'package-inspect'
            if (!$app) {throw 'PackageInspect unavailable. Use an intact Full desktop installation.'}
            $packageTool=$app.path
            if ($Rest.Count -gt 1) {
                # Resolve this game's files in its own working directory, preserving any explicit sandbox.
                $portable=$true
            }
        } else {
            $bin=Invoke-BeBuildBin -Wang (Get-Wang) -Root $root -Entry "$root/src/tools/PackageInspect.wang" -OutDir "$root/build/package-tools" -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 120 -RequireOwnership
            $packageTool=$bin.Exe.FullName
        }
        if($portable){$packageRoot=$Rest[1];$Rest[1]='.';$Rest[0]='portable-'+$Rest[0]}
        Push-Location -LiteralPath $packageRoot -ErrorAction Stop
        try { Invoke-BeProcess $packageTool $Rest 40 } finally { Pop-Location }
    }
    "library" {
        $usage='Usage: be library list PACKAGE | verify PACKAGE GROUP | import PACKAGE GROUP PROJECT | export PACKAGE NEW_DIRECTORY [RESOURCE ...]'
        if($Rest.Count -gt 0 -and $Rest[0] -ceq 'export'){
            if($Rest.Count -lt 3){throw $usage}
            $resources=[string[]]@($Rest | Select-Object -Skip 3)
            & "$root/tools/library-export.ps1" -Source $Rest[1] -Out $Rest[2] -Resource $resources
            return
        }
        if(!$Rest.Count -or $Rest[0] -cnotin 'list','verify','import'){throw $usage}
        $count=@{list=2;verify=3;import=4}[$Rest[0]]
        if($Rest.Count -ne $count){throw $usage}
        $options=@{Action=$Rest[0];Package=$Rest[1]}
        if($count -ge 3){$options.Group=$Rest[2]}
        if($count -eq 4){$options.Project=$Rest[3]}
        & "$root/tools/asset-library.ps1" @options
    }
    "asset" {
        $usage='Usage: be asset cook PROJECT PLATFORM [GROUP] | texture PROJECT ASSET PLATFORM CODEC | ensure PROJECT | verify PROJECT | resolve PROJECT ASSET_OR_GUID | refs PROJECT [ASSET_OR_GUID] | pin PROJECT [ASSET_OR_GUID] | rename PROJECT ASSET_OR_GUID NEW_NAME [--preview | --apply --expect SHA256] | move PROJECT ASSET_OR_GUID NEW_PATH [--preview | --apply --expect SHA256] | aseprite PROJECT ASSET [FRAME] | gltf PROJECT ASSET [--skinned] | mmd PROJECT ASSET [--motion assets/clip.vmd] [--textures] | live2d PROJECT ASSET [--sample MS] | vfx PROJECT ASSET [--event NAME] [--ticks N] [--set ID FIELD VALUE [--apply --expect SHA256]] | obj PROJECT ASSET | tiled PROJECT ASSET'
        if(!$Rest.Count -or $Rest[0] -cnotin @('cook','texture','ensure','verify','resolve','refs','pin','rename','move','aseprite','gltf','mmd','live2d','vfx','obj','tiled')){throw $usage}
        $action=$Rest[0]
        if($action -ceq 'cook'){
            if($Rest.Count -notin 3,4){throw 'Usage: be asset cook PROJECT PLATFORM [GROUP]'}
            $job=@{Project=$Rest[1];Graph=(Join-Path $Rest[1] 'assets/game.graph.json');Platform=$Rest[2]}
            if($Rest.Count -eq 4){$job.AssetGroup=$Rest[3]}
            $plan=& "$root/tools/cook-graph.ps1" @job
            [ordered]@{format='be.asset-cook/1';platform=$Rest[2];group=$plan.Group;cooked=$plan.Cooked;reused=$plan.Reused
                texture=$plan.TextureCook} | ConvertTo-Json -Compress -Depth 4
            return
        }
        if($action -ceq 'texture'){
            if($Rest.Count -ne 5){throw $usage}
            & "$root/tools/asset-guid.ps1" -Action texture -Project $Rest[1] -Source $Rest[2] -Target $Rest[3] -Codec $Rest[4]
            return
        }
        if($action -ceq 'aseprite'){
            if($Rest.Count -notin 3,4){throw $usage}
            $options=@{Project=$Rest[1];Asset=$Rest[2]}
            if($Rest.Count -eq 4){$options.Frame=[int]$Rest[3]}
            & "$root/tools/aseprite-import.ps1" @options
            return
        }
        if($action -ceq 'vfx'){
            if($Rest.Count -lt 3 -or $Rest.Count -gt 14){throw $usage}
            $tail=[string[]]@($Rest | Select-Object -Skip 3)
            & "$root/tools/vfx-graph.ps1" -Project $Rest[1] -Asset $Rest[2] -Options $tail
            return
        }
        if($action -ceq 'live2d'){
            if($Rest.Count -notin 3,5 -or ($Rest.Count -eq 5 -and $Rest[3] -cne '--sample')){throw $usage}
            $options=@{Project=$Rest[1];Asset=$Rest[2]}
            if($Rest.Count -eq 5){$options.SampleMs=$Rest[4]}
            & "$root/tools/live2d-asset.ps1" @options
            return
        }
        if($action -ceq 'mmd'){
            if($Rest.Count -lt 3 -or $Rest.Count -gt 6){throw $usage}
            $opts=@{}
            for($i=3;$i -lt $Rest.Count;$i++){
                if($Rest[$i] -ceq '--textures' -and !$opts.ContainsKey('Textures')){ $opts.Textures=$true }
                elseif($Rest[$i] -ceq '--motion' -and !$opts.ContainsKey('Motion') -and $i+1 -lt $Rest.Count){
                    $i++
                    if(!$Rest[$i] -or $Rest[$i].StartsWith('--')){throw $usage}
                    $opts.Motion=$Rest[$i]
                } else {throw $usage}
            }
            & "$root/tools/gltf-asset.ps1" -Mmd -Project $Rest[1] -Asset $Rest[2] @opts
            return
        }
        if($action -ceq 'gltf'){
            if($Rest.Count -ne 3 -and !($Rest.Count -eq 4 -and $Rest[3] -ceq '--skinned')){throw $usage}
            & "$root/tools/gltf-asset.ps1" -Project $Rest[1] -Asset $Rest[2] -Skinned:($Rest.Count -eq 4)
            return
        }
        if($action -cin @('obj','tiled')){
            if($Rest.Count -ne 3){throw $usage}
            & "$root/tools/text-asset.ps1" -Kind $action -Project $Rest[1] -Asset $Rest[2]
            return
        }
        $expected=@{ensure=2;verify=2;resolve=3;refs=2;pin=2;rename=4;move=4}[$action]
        if($Rest.Count -lt 2){throw $usage}
        $options=@{Action=$action;Project=$Rest[1]}
        if($action -in 'refs','pin'){
            if($Rest.Count -notin $expected,($expected+1)){throw $usage}
        } elseif($action -in 'rename','move'){
            if($Rest.Count -eq 5 -and $Rest[4] -ceq '--preview'){$options.Preview=$true}
            elseif($Rest.Count -eq 7 -and $Rest[4] -ceq '--apply' -and $Rest[5] -ceq '--expect' -and $Rest[6] -cmatch '\A[0-9a-f]{64}\z'){$options.Expect=$Rest[6]}
            elseif($Rest.Count -ne 4){throw $usage}
            $options.Source=$Rest[2];$options.Target=$Rest[3]
        } elseif($Rest.Count -ne $expected){throw $usage}
        if($Rest.Count -ge 3 -and $action -in 'resolve','refs','pin'){$options.Source=$Rest[2]}
        & "$root/tools/asset-guid.ps1" @options
    }
    "assetbundle" {
        if(!$Rest.Count -or $Rest[0] -cnotin @('pack','list','read')){throw 'Expected assetbundle pack, list or read'}
        $node = (Get-Command (Get-BeExecutableName 'node'), 'node' -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
        Invoke-BeProcess $node (@("$root/tools/assetbundle.mjs") + $Rest) 600
    }
    "asmdef" {
        & "$root/tools/asmdef.ps1" @Rest
    }
    "tween" { & "$root/tools/tween-preview.ps1" @Rest }
    "pm" {
        switch ($Rest[0]) {
            'build' { & "$root/pm/build.ps1" }
            'test' { & "$root/pm/tests/verify.ps1" }
            'open' {
                if($Rest.Count -ne 2){throw 'Usage: be pm open PROJECT'}
                $binary=if(Test-Path -LiteralPath "$root/pm/build.ps1"){"$root/build/pm/blackengine-PM.exe"}else{"$root/pm/blackengine-PM.exe"}
                Invoke-BeProcess $binary @('--project',$Rest[1],'--window') 28800
            }
            default {throw 'Usage: be pm build | test | open PROJECT'}
        }
    }
    "table" {
        if($Rest.Count -ne 2){throw 'Usage: be table WORKBOOK.xlsx SHEET'}
        & "$scripts/import-table.ps1" -Workbook $Rest[0] -Sheet $Rest[1]
    }
    { $_ -in 'preview','cui' } {
        if($Command -eq 'cui' -and $Rest.Count -and $Rest[0] -eq 'texture'){
            if($Rest.Count -ne 4){throw 'Usage: be cui texture INPUT.png astc|etc2|bc1|bc7 OUTPUT.ktx'}
            & "$scripts/texture-pack.ps1" -Source $Rest[1] -Format $Rest[2] -Output $Rest[3]
            exit $LASTEXITCODE
        }
        if($Command -eq 'cui' -and $Rest.Count -and $Rest[0] -eq 'verify-input'){
            if($Rest.Count -ne 3){throw 'Usage: be cui verify-input STEPS.tsv REPORT.json'}
            . "$scripts/input-plan.ps1"
            try {
                $verified=Test-BeInputEvidence $Rest[1] $Rest[2]
                $verified | ConvertTo-Json -Compress
                if (!$verified.ok) { exit 1 }
            } catch {
                @{ok=$false;verified=$false;error=$_.Exception.Message} | ConvertTo-Json -Compress
                exit 2
            }
            return
        }
        if($Rest.Count -and $Rest[0] -eq 'layout'){
            if($Rest.Count -lt 2 -or $Rest.Count -gt 3 -or !$Rest[1].Trim() -or ($Rest.Count -eq 3 -and $Rest[2] -ne 'matrix')){
                throw 'Usage: be preview layout FILE.bel [matrix] | be cui layout FILE.bel [matrix]'
            }
            & "$scripts/layout-input.ps1" -Steps "$scripts/../examples/input/import-layout.steps.tsv" -LayoutFile $Rest[1] -Matrix:($Rest.Count -eq 3) -DataOnly:($Command -eq 'cui')
            exit $LASTEXITCODE
        }
        if($Rest.Count -and $Rest[0] -eq 'panels'){
            $matrix=$Rest[-1] -eq 'matrix'
            $length=$Rest.Count-[int]$matrix
            if($length -lt 2 -or $length -gt 3 -or !$Rest[1].Trim()){
                throw 'Usage: be cui panels PROJECT/Editor [STEPS.tsv] [matrix]'
            }
            $steps=if($length -eq 3){$Rest[2]}else{"$scripts/../examples/input/panels.steps.tsv"}
            & "$scripts/layout-input.ps1" -Steps $steps -PanelDir $Rest[1] -Matrix:$matrix -DataOnly:($Command -eq 'cui')
            exit $LASTEXITCODE
        }
        if($Rest.Count -and $Rest[0] -eq 'styles'){
            if($Rest.Count -lt 2 -or $Rest.Count -gt 3 -or !$Rest[1].Trim() -or ($Rest.Count -eq 3 -and $Rest[2] -ne 'matrix')){
                throw 'Usage: be preview styles PROJECT/Editor [matrix] | be cui styles PROJECT/Editor [matrix]'
            }
            & "$scripts/layout-input.ps1" -Steps "$scripts/../examples/input/styles.steps.tsv" -ThemeDir $Rest[1] -Matrix:($Rest.Count -eq 3) -DataOnly:($Command -eq 'cui')
            exit $LASTEXITCODE
        }
        if($Rest.Count -and $Rest[0] -eq 'docking'){
            if($Rest.Count -lt 2 -or $Rest.Count -gt 3 -or ($Rest.Count -eq 3 -and $Rest[2] -ne 'matrix')){
                throw 'Usage: be preview docking STEPS.tsv [matrix] | be cui docking STEPS.tsv [matrix]'
            }
            & "$scripts/layout-input.ps1" -Steps $Rest[1] -Matrix:($Rest.Count -eq 3) -DataOnly:($Command -eq 'cui')
            exit $LASTEXITCODE
        }
        if($Rest.Count -and $Rest[0] -eq 'input'){
            if($Rest.Count -ne 2){throw 'Usage: be preview input STEPS.tsv | be cui input STEPS.tsv'}
            & "$scripts/studio-input.ps1" -Steps $Rest[1] -DataOnly:($Command -eq 'cui')
            exit $LASTEXITCODE
        }
        if($Command -eq 'cui' -and $Rest.Count -and $Rest[0] -eq 'canvas-gpu'){
            & "$scripts/canvas-gpu.ps1" -Commands @($Rest | Select-Object -Skip 1)
            exit $LASTEXITCODE
        }
        if($Rest.Count -and $Rest[0] -eq 'mix'){
            if($Rest.Count -lt 2){throw 'Usage: be cui mix bgm=FILE.wav [voice=FILE.wav ...] [seek=MS] [span=MS] [out=NEW.wav] [project=DIR]'}
            & "$scripts/mix.ps1" -Commands @($Rest | Select-Object -Skip 1) -JsonLines:($Command -eq 'cui')
            return
        }
        $mode='material';$model='';$clip='';$offset=0
        if($Rest.Count){$mode=$Rest[0];$offset=1}
        if($mode -in 'model','animation','audio','canvas' -and $Rest.Count -gt 1){$model=$Rest[1];$offset=2}
        if($mode -eq 'animation' -and $Rest.Count -gt 2){$clip=$Rest[2];$offset=3}
        $tokens=@($Rest | Select-Object -Skip $offset)
        & "$scripts/preview.ps1" -Mode $mode -Model $model -Clip $clip -Commands $tokens -JsonLines:($Command -eq 'cui') -DataOnly:($mode -eq 'canvas' -and $Command -eq 'cui')
    }
    { $_ -in 'studio','editor' } {
        if ($Rest.Count -and $Rest[0] -in 'admin','shots') { Invoke-BeStudio $Rest[0]; return }
        if ($Rest.Count -and $Rest[0] -cin 'inspect','preview','patch','check','log') {
            try {
                & "$scripts/editor.ps1" -Project $Rest[0] -HeadlessArgs @($Rest | Select-Object -Skip 1)
            } catch {
                # For the outer CLI, the editor has already emitted its one JSON
                # response. Keep native validation and revision-conflict codes.
                # Calls from another PowerShell script still get an exception.
                $code=$_.Exception.Data['BlackEngine.EditorExit']
                if ($code -in 2,3 -and !$MyInvocation.ScriptName -and $MyInvocation.InvocationName -notin '&','.') {
                    exit $code
                }
                throw
            }
            return
        }
        & "$scripts/editor.ps1" @Rest
    }
    "sandbox" { if ($Rest.Count) { Invoke-BeStudio $Rest[0] } else { Invoke-BeStudio "editor" } }
    "build-all" { & "$scripts/build.ps1"; & "$root/pm/build.ps1"; & "$root/editor/build.ps1" }
    "maintain" { Invoke-BeCacheMaintenance }
    "verify-shots" {
        Push-Location $root
        try { Invoke-BeProcess (Get-Wang) @('run','src/tools/VerifyShots.wang') 60 }
        finally { Pop-Location }
    }
    "build" {
        if ($Rest.Count -ge 2 -and $Rest[0] -in 'windows','macos','web','ios','apk','aab','android','linux') {
            & "$root/tools/be.ps1" player @Rest
            return
        }
        $opts = @{}
        $i = 0
        while ($i -lt $Rest.Count) {
            $token = $Rest[$i]
            switch -Regex ($token) {
                '^(?i)-(Quiet|Force|NoCache)$' { $opts[$Matches[1]] = $true; $i++ }
                '^(?i)-(Entry|Output)$' {
                    if ($i + 1 -ge $Rest.Count) { throw "Missing value for $token" }
                    $name = if ($Matches[1] -ieq 'Output') { 'Out' } else { $Matches[1] }; $opts[$name] = $Rest[$i + 1]; $i += 2
                }
                '^(?i)-TimeoutSeconds$' {
                    if ($i + 1 -ge $Rest.Count) { throw 'Missing value for -TimeoutSeconds' }
                    $opts['TimeoutSeconds'] = [int]$Rest[$i + 1]; $i += 2
                }
                default { throw "Unknown be build option: $token" }
            }
        }
        & (Join-Path $scripts "build.ps1") @opts
    }
    "push" {
        if ($Rest.Count) { throw 'Usage: be push' }
        & "$scripts/push-main.ps1"
    }
    "sync" {
        if ($Rest.Count) { throw 'Usage: be sync' }
        & "$scripts/sync-main.ps1"
    }
    "impact" {
        . "$scripts/test-impact.ps1"
        Get-BeEnginePlan $root $Rest | ConvertTo-Json -Compress
    }
    "unit" {
        if (!$Rest.Count) { throw 'Specify reviewed editor units, e.g. be unit tab_strip:drag_scroll' }
        & "$root/editor/tools/verify-headless.ps1" -Only ($Rest -join ',')
    }
    "dev" {
        $sync=& "$scripts/sync-main.ps1" | ConvertFrom-Json
        if (!$Rest.Count -or ($Rest.Count -eq 1 -and $Rest[0] -ceq 'once')) { $Rest=@('auto') }
        if ($Rest -contains 'all') { throw 'be dev runs focused checks only' }
        $check=& $PSCommandPath test @Rest | ConvertFrom-Json
        [ordered]@{sync=$sync.status;head=$sync.head;syncMs=$sync.ms;check=$check} | ConvertTo-Json -Depth 5 -Compress
    }
    "agent" {
        if (!$Rest.Count) { $Rest=@('tools') }
        if ((Get-BeInstalledBundle) -or [IO.File]::Exists("$root/distribution.json")) {
            # Do not fall back to a compiler or sources for an incomplete installation.
            $agent=Get-BeInstalledApp 'agent'
            if (!$agent) {throw 'Agent CLI unavailable. Use an intact Full desktop installation.'}
            if ($Rest[0] -eq 'wanglib') {throw 'Legacy wanglib diagnostics require a trusted source checkout.'}
            if ($Rest[0] -cnotin 'tools','resources','resource','stats','call','batch','pack','data') {
                throw 'Usage: be agent tools|resources|resource URI|stats|call TOOL [JSON]|batch JSON|pack [text]|data set-int ...'
            }
            Invoke-BeProcess $agent.path $Rest 600 -SlotWaitSeconds 30
        } else {
            Invoke-BeProcess (Get-Wang) (@('run',(Join-Path $root 'src/AgentCli.wang'),'--') + $Rest) 600
        }
    }
    "test" {
        $automatic=$Rest.Count -eq 1 -and $Rest[0] -ceq 'auto'
        if ($automatic) {
            . "$scripts/test-impact.ps1"
            $plan=Get-BeEnginePlan $root @()
            if (!$plan.changed.Count) {
                [ordered]@{scope='engine';status='no_engine_changes';ms=$plan.ms} | ConvertTo-Json -Compress
                return
            }
            if ($plan.unmatched.Count -or $plan.tests.Count -gt 8) {
                throw "Review coverage with be impact and select tests explicitly ($($plan.tests.Count) files, $($plan.unmatched.Count) unmatched)"
            }
            $Rest=$plan.tests
        }
        if (!$Rest.Count) { throw 'Specify related engine tests, e.g. be test tests/ObjectPool.test.wang' }
        if ($Rest.Count -eq 1 -and $Rest[0] -ceq 'all') {
            & (Join-Path $scripts "test.ps1")
        } else {
            $summary=& (Join-Path $scripts "test.ps1") -TestFile $Rest -RequireNativeCoverage | ConvertFrom-Json -AsHashtable
            if ($automatic) { $summary.planMs=$plan.ms }
            $summary | ConvertTo-Json -Compress
        }
    }
    "hot" {
        $opts=@{}
        $i=0
        while($i -lt $Rest.Count){
            $token=$Rest[$i]
            if($token -in '-IncludeLive','--include-live'){$opts.IncludeLive=$true}
            elseif($token -in '-IncludeSchema','--include-schema'){$opts.IncludeSchema=$true}
            elseif($token -in '-KeepWork','--keep-work'){$opts.KeepWork=$true}
            elseif($token -in '-SkipRuntimeTests','--skip-runtime-tests'){$opts.SkipRuntimeTests=$true}
            elseif($token -in '-SkipBundleSuite','--skip-bundle-suite'){$opts.SkipBundleSuite=$true}
            elseif($token -in '-SkipSignatureSuite','--skip-signature-suite'){$opts.SkipSignatureSuite=$true}
            elseif($token -in '-OutDir','--out-dir'){
                $i+=1; if($i -ge $Rest.Count){throw 'Usage: be hot [-IncludeLive] [-IncludeSchema] [-Project P] [-OutDir DIR]'}; $opts.OutDir=$Rest[$i]
            }
            elseif($token -in '-Project','--project'){
                $i+=1; if($i -ge $Rest.Count){throw 'Usage: be hot [-IncludeLive] [-IncludeSchema] [-Project P] [-OutDir DIR]'}; $opts.Project=$Rest[$i]
            }
            else{throw "Unknown hot option: $token"}
            $i+=1
        }
        & "$root/tools/verify-hot-update.ps1" @opts
        return
    }
    "deps" {
        $options=@{}
        $i=0
        while($i -lt $Rest.Count){
            switch($Rest[$i]){
                '-Portable' {$options.Portable=$true}
                '-Declarations' {$options.Declarations=$true}
                '-OutFile' { if($i+1 -ge $Rest.Count){throw 'Usage: be deps [PATH] [-Portable] [-Declarations] [-OutFile FILE]'}; $options.OutFile=$Rest[$i+1]; $i+=1 }
                default { if($options.ContainsKey('Path')){throw 'Usage: be deps [PATH] [-Portable] [-Declarations] [-OutFile FILE]'}; $options.Path=$Rest[$i] }
            }
            $i+=1
        }
        if(!$options.ContainsKey('Path')){$options.Path=$root}
        & "$root/tools/package-graph.ps1" @options
    }
    "shader" {
        $usage='Usage: be shader [verify|lint|sources|probe] [-RequireGpu]'
        $action=if($Rest.Count -ge 1){$Rest[0]}else{'verify'}
        if($action -cnotin 'verify','lint','sources','probe'){throw $usage}
        $options=@{Action=$action}
        if($Rest -contains '-RequireGpu' -or $Rest -contains '--require-gpu'){$options.RequireGpu=$true}
        & "$root/tools/shader2d.ps1" @options
    }
    "pack" {
        if($Rest.Count -gt 2 -or ($Rest.Count -eq 1 -and $Rest[0] -cnotin 'plan','msi') -or
           ($Rest.Count -eq 2 -and ($Rest[0] -cne 'plan' -or $Rest[1] -cne 'msi'))){
            throw 'Usage: be pack [plan] [msi]'
        }
        & "$scripts/pack.ps1" -Plan:($Rest -contains 'plan') -Msi:($Rest -contains 'msi')
    }
    "ci" {
        $opts=@{}
        $i=0
        while ($i -lt $Rest.Count) {
            $token=$Rest[$i]
            if ($token -cnotmatch '^--[A-Za-z][A-Za-z0-9-]*$') {
                if (!$opts.ContainsKey('Action')) { $opts.Action=$token; $i++; continue }
                throw "Unknown ci argument: $token"
            }
            if ($token -in '--plan','--msi','--no-model','--no-downloader') {
                $opts[$token.TrimStart('-').Replace('-','')]=$true
                $i++
            } elseif ($token -in '--target','--version','--project','--out') {
                if ($i+1 -ge $Rest.Count) { throw "Missing value for $token" }
                $opts[$token.TrimStart('-')]=$Rest[$i+1]
                $i+=2
            } else { throw "Unknown ci option: $token" }
        }
        $forward=@{ Action=$(if($opts.ContainsKey('Action')){$opts.Action}else{'plan'}) }
        foreach ($k in 'Target','Version','Project','Out') { if ($opts.ContainsKey($k)) { $forward[$k]=$opts[$k] } }
        foreach ($pair in @(@('plan','Plan'),@('msi','Msi'),@('nomodel','NoModel'),@('nodownloader','NoDownloader'))) {
            if ($opts.ContainsKey($pair[0])) { $forward[$pair[1]]=$true }
        }
        & "$root/tools/be-build.ps1" @forward
        if ($LASTEXITCODE) { exit $LASTEXITCODE }
        return
    }
    "update" {
        $sub=if($Rest.Count){$Rest[0]}else{'check'}
        $opts=@{}
        $start=1
        if ($sub -cin @('check','latest','update','rollback')) { $opts.Action=$sub }
        elseif ($sub -cmatch '^\d+\.\d+\.\d+') { $opts.Action='update'; $opts.Version=$sub }
        else { throw 'Usage: be update check|latest|<version>|rollback [version] [--dry-run] [--install-root DIR]' }
        $i=$start
        while ($i -lt $Rest.Count) {
            $token=$Rest[$i]
            if ($token -ceq '--dry-run') { $opts.DryRun=$true; $i++ }
            elseif ($token -in @('--install-root','--api','--release-base','--sums') -and $i+1 -lt $Rest.Count) {
                $opts[$token.TrimStart('-')]=$Rest[$i+1]; $i+=2
            } elseif (!$token.StartsWith('-') -and ($opts.Action -ceq 'rollback' -or $opts.Action -ceq 'update') -and !$opts.ContainsKey('Version')) {
                $opts.Version=$token; $i++
            } else { throw 'Usage: be update check|latest|<version>|rollback [version] [--dry-run] [--install-root DIR]' }
        }
        & "$root/tools/be-build.ps1" @opts
        if ($LASTEXITCODE) { exit $LASTEXITCODE }
        return
    }
    "libraries" {
        if ($Rest.Count) { throw 'Usage: be libraries' }
        & "$root/tools/wang-libraries.ps1"
        return
    }
    "sdk" {
        $sub=if($Rest.Count){$Rest[0]}else{'list'}
        if ($sub -cnotin @('list','status','ensure')) { throw 'Usage: be sdk list|status|ensure [MACRO|all] [--dry-run] [--sibling-root DIR]' }
        $opts=@{ Action=$sub }
        $i=1
        while ($i -lt $Rest.Count) {
            $token=$Rest[$i]
            if ($token -ceq '--dry-run') { $opts.DryRun=$true; $i++ }
            elseif ($token -ceq '--sibling-root' -and $i+1 -lt $Rest.Count) { $opts.SiblingRoot=$Rest[$i+1]; $i+=2 }
            elseif (!$token.StartsWith('-') -and !$opts.ContainsKey('Macro')) { $opts.Macro=$token; $i++ }
            else { throw 'Usage: be sdk list|status|ensure [MACRO|all] [--dry-run] [--sibling-root DIR]' }
        }
        & "$root/tools/sdk-repos.ps1" @opts
        if ($LASTEXITCODE) { exit $LASTEXITCODE }
        return
    }
    "android" {
        $sub=if($Rest.Count){$Rest[0]}else{'status'}
        if($sub -ceq 'embed'){
            $embedAction=if($Rest.Count -gt 1){$Rest[1]}else{'status'}
            if($embedAction -cnotin @('plan','status','build') -or $Rest.Count -gt 2){throw 'Usage: be android embed plan|status|build'}
            if (Get-BeInstalledBundle) {
                $mode=if ($embedAction -eq 'build') {'Install'} else {'Status'}
                & "$root/tools/platform-runtime.ps1" -Target android -Action $mode | ConvertTo-Json -Depth 6 -Compress
                return
            }
            & "$root/tools/android/build-embed.ps1" -Action $embedAction -Root $root
            if($LASTEXITCODE){exit $LASTEXITCODE}
            return
        }
        if($sub -cnotin @('plan','status','ensure') -or $Rest.Count -gt 1){throw 'Usage: be android plan|status|ensure | embed plan|status|build'}
        if (Get-BeInstalledBundle) {
            if ($sub -eq 'ensure') { & "$root/tools/platform-setup.ps1" -Target android -Action Install; return }
            . "$root/tools/wang.ps1"
            & "$root/tools/android/ensure-toolchain.ps1" -Action $sub -Root (Get-BeAndroidRoot)
        } else { & "$root/tools/android/ensure-toolchain.ps1" -Action $sub -Root $root }
        if($LASTEXITCODE){exit $LASTEXITCODE}
        return
    }
    "remote" {
        $sub=if($Rest.Count){$Rest[0]}else{'config'}
        if (![IO.File]::Exists("$root/tools/remote-build.ps1")) {
            throw 'Remote CI hosting is not installed with the editor. Use Build Config to register an existing worker.'
        }
        if ($sub -cnotin @('serve','config','submit','request','artifact')) {
            throw 'Usage: be remote serve|config|submit|request|artifact [options]'
        }
        $opts=@{ Mode=$sub }
        $i=1
        while ($i -lt $Rest.Count) {
            $token=$Rest[$i]
            if ($token -in @('--allow-lan','--quiet')) { $opts[$token.TrimStart('-').Replace('-','')]=$true; $i++ }
            elseif ($token -in @('--bind','--port','--password','--token','--owner-pid','--max-requests','--url','--method','--path','--body','--job','--out','--config') -and $i+1 -lt $Rest.Count) {
                $name=$token.TrimStart('-').Replace('-','')
                if ($name -in 'port','ownerpid','maxrequests') { $opts[$name]=[int]$Rest[$i+1] }
                else { $opts[$name]=$Rest[$i+1] }
                $i+=2
            } elseif (!$token.StartsWith('-') -and $sub -eq 'submit' -and !$opts.ContainsKey('Body')) {
                $opts.Body=$token; $i++
            } else { throw 'Usage: be remote serve|config|submit|request|artifact [options]' }
        }
        & "$root/tools/remote-build.ps1" @opts
        if ($LASTEXITCODE) { exit $LASTEXITCODE }
        return
    }
    "shots" {
        $beDir = Join-Path $root "build/be"
        $exe = Get-BeBuiltExecutable $beDir 'blackengine'
        if (-not $exe) { & (Join-Path $scripts "build.ps1") | Out-Null; $exe = Get-BeBuiltExecutable $beDir 'blackengine' }
        Invoke-BeProcess $exe.FullName @("--mode","shots","--out",(Join-Path $root "build/shots"))
    }
    "serve" {
        & "$root/tools/hot-server.ps1" -CliArgs $Rest
        if ($LASTEXITCODE) { exit $LASTEXITCODE }
    }
    "cloud" {
        if ($Rest.Count -gt 3) { throw 'Usage: be cloud check|verify|run [all|game|gateway] [SERVER_ROOT]' }
        $options=@{}
        if ($Rest.Count -ge 1) { $options.Action=$Rest[0] }
        if ($Rest.Count -ge 2) { $options.Role=$Rest[1] }
        if ($Rest.Count -eq 3) { $options.ServerRoot=$Rest[2] }
        & "$root/tools/simple-cloud-server.ps1" @options
    }
    "cinematic" {
        $action=if($Rest.Count){$Rest[0]}else{'list'}
        if($action -cnotin @('list','import','inspect','render','convert','story')){
            throw 'Usage: be cinematic list | import LESSON PROJECT | inspect FILE [MS] | render FILE PNG [MS] | convert TABLE FILE | story FILE [SIGNAL] [TICKS] [FACT=VALUE ...]'
        }
        $options=@{Action=$action}
        if($Rest.Count -ge 2){$options.InputPath=$Rest[1]}
        if($action -eq 'story'){
            if($Rest.Count -ge 3 -and $Rest[2] -cne '-'){$options.Signal=$Rest[2]}
            if($Rest.Count -ge 4){$options.Ticks=$Rest[3]}
            if($Rest.Count -ge 5){$options.Facts=@($Rest | Select-Object -Skip 4)}
        }elseif($action -eq 'inspect'){
            if($Rest.Count -ge 3){$options.AtMs=$Rest[2]}
            if($Rest.Count -ge 4){$options.Language=$Rest[3]}
            if($Rest.Count -gt 4){throw 'Usage: be cinematic inspect FILE [MS] [LANGUAGE]'}
        }else{
            if($Rest.Count -ge 3){$options.Destination=$Rest[2]}
            if($Rest.Count -ge 4){$options.AtMs=$Rest[3]}
            if($Rest.Count -ge 5){$options.Language=$Rest[4]}
            if($Rest.Count -gt 5 -or ($Rest.Count -gt 3 -and $action -ne 'render')){
                throw 'Unexpected arguments for cinematic action'
            }
        }
        & "$root/tools/cinematic.ps1" @options
    }
    "git" {
        if($Rest.Count -lt 2){throw 'Usage: be git ACTION PROJECT [PATH|MESSAGE|REF] [CHOICE TOKEN [RESULT_FILE]]'}
        $action=$Rest[0].ToLowerInvariant()
        $options=@{Action=$action;Project=$Rest[1]}
        switch($action){
            {$_ -in 'status','fetch','push'} {if($Rest.Count -ne 2){throw "Usage: be git $action PROJECT"}}
            {$_ -in 'diff','preview','stage'} {
                if($Rest.Count -ne 3){throw "Usage: be git $action PROJECT PATH"}
                $options.Path=$Rest[2]
            }
            'commit' {if($Rest.Count -ne 3){throw 'Usage: be git commit PROJECT MESSAGE'}; $options.Message=$Rest[2]}
            'merge' {if($Rest.Count -ne 3){throw 'Usage: be git merge PROJECT REF'}; $options.Ref=$Rest[2]}
            'resolve' {
                if($Rest.Count -notin 5,6){throw 'Usage: be git resolve PROJECT PATH ours|theirs|result TOKEN [RESULT_FILE]'}
                $options.Path=$Rest[2];$options.Choice=$Rest[3];$options.Expected=$Rest[4]
                if($Rest.Count -eq 6){$options.ResultPath=$Rest[5]}
            }
            default {throw "Unknown project Git command $action"}
        }
        & "$root/tools/project-git.ps1" @options
    }
    "render" {
        if ($Rest.Count -and $Rest[0] -eq "admin") { Invoke-BeStudio 'admin'; return }
        if ($Rest.Count -and $Rest[0] -eq "editor") { & "$scripts/editor.ps1" ($Rest | Select-Object -Skip 1 -First 1); return }
        $mode = if ($Rest.Count -ge 1) { $Rest[0] } else { "demo" }
        $beDir = Join-Path $root "build/be"
        $exe = Get-BeBuiltExecutable $beDir 'blackengine'
        if (-not $exe) { & (Join-Path $scripts "build.ps1") | Out-Null; $exe = Get-BeBuiltExecutable $beDir 'blackengine' }
        $extra = @("--mode", $mode) + ($Rest | Select-Object -Skip 1)
        Invoke-BeProcess $exe.FullName $extra
    }
    "status" {
        $wang = Get-Wang
        "root      : $root"
        "wang      : $wang"
        "wang ver  : " + ((Invoke-BeProcess $wang @("version") 20) | Select-Object -First 1)
        "targets   :"
        (Invoke-BeProcess $wang @("targets") 20) | Select-Object -First 4 | ForEach-Object { "  $_" }
        "sources   : " + ((Get-ChildItem (Join-Path $root "src") -Recurse -Filter *.wang | Measure-Object).Count) + " .wang files"
        "last shot : "
        Get-ChildItem (Join-Path $root "build/shots") -Filter *.png -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTime -Descending | Select-Object -First 5 |
            ForEach-Object { "  $($_.Name)  $([math]::Round($_.Length/1MB,2)) MB" }
    }
    default {
        "usage: be <editor inspect PROJECT agent|editor inspect PROJECT studio|editor preview PROJECT studio --recipe JSON|editor patch PROJECT studio --recipe JSON --expect SHA --expect-next SHA|editor inspect PROJECT scene --query TEXT|editor preview PROJECT game|scene --expect SHA ...|asmdef validate DIR|asmdef prune DIR --entries a,b|template init SOURCE PROJECT [--git|--http]|demo list|init NAME PROJECT|fetch NAME [http|git] [ORIGIN]|clone HTTPS_URL NEW_DIRECTORY|demo reef|dungeon|pet [check|play|proof]|ide [open] vscode|openidea ...|ide tasks ...|asset vfx PROJECT ASSET ...|asset live2d PROJECT ASSET [--sample MS]|audit check PROJECT REGION/VENDOR|audit stage PROJECT REGION/VENDOR NEW_DIRECTORY|library list|verify|import|export ...|assetbundle pack|list|read ...|serve -Project DIR [-Mode feed|cdn|auto|static] [-Port 6570]|-Root DIR [-Port 6570]|pm [build|test|open PROJECT]|table WORKBOOK.xlsx SHEET|cui texture INPUT.png FORMAT NEW.ktx|cui canvas-gpu INPUT.canvas NEW.png [tick=N] [verify]|preview|cui [panels PROJECT/Editor [STEPS.tsv] [matrix]|layout FILE.bel [matrix]|docking STEPS.tsv [matrix]|input STEPS.tsv|verify-input STEPS.tsv REPORT.json|material|model OBJ|animation OBJ CLIP|audio FILE.wav|canvas FILE.canvas|mix TRACK=FILE.wav ...] [commands...]|editor [build|smoke|project-directory]|sandbox [admin|shots|smoke]|maintain|build|build-all|sync|push|impact [SOURCE ...]|dev [SELECTOR ...]|unit SELECTOR ...|test auto/SELECTOR ...|shader [verify|lint|sources|probe]|hot [-IncludeLive] [-IncludeSchema] [-Project P]|agent tools|resources|resource URI|stats|call TOOL [JSON]|batch JSON|pack [text]|render [mode]|pack [plan] [msi]|ci plan|pack|project|verify [--target T] [--version V] [--project P] [--plan]|remote serve|config|submit|request|artifact [options]|update check|latest|<version>|rollback [version]|sdk list|status|ensure [MACRO|all] [--dry-run]|android plan|status|ensure|embed plan|status|build|libraries|shots|verify-shots|tween open/sample/shot/smoke|status>"
    }
}
