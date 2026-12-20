# be — BlackEngine one-stop local CLI (no CI, no MSVC required for the Cranelift path).
#   be pm build|test|open PROJECT    standalone production planner
#   be build    native AOT build of src/main.wang
#   be sync | impact [src/file.wang ...] | dev [test selectors ...]
#   be test auto | name[:function] ... | tests/name.test.wang ...
#   be shader [verify|lint|sources|probe] [-RequireGpu]   2D shader suite / diagnostics (host-routed)
#   be hot [-IncludeLive] [-IncludeSchema] [-Project P]   local signed hot-update verification loop
#   be unit tab_strip:drag_scroll,docktree:group_merge    reviewed editor units
#   be render   run the packed binary: demo | editor | game | bench
#   be pack [plan] [msi]     portable ZIP by default, plan creates no artifacts
#   be library list PACKAGE | verify PACKAGE GROUP | import PACKAGE GROUP PROJECT
#   be asset ensure PROJECT | verify PROJECT | resolve PROJECT ID | refs PROJECT [ID] | pin PROJECT [ID] | rename PROJECT ASSET NAME | move PROJECT ASSET PATH | aseprite PROJECT ASSET [FRAME] | gltf PROJECT ASSET
#   be shots    render reference frames into build\shots
#   be serve -Project DIR | -Root DIR [-Mode feed|cdn|auto|static] [-Port 6570] | -Mount [mode:]PREFIX=DIR ...   local hot-update/CDN server
#   be agent tools|resources|resource URI|stats|call TOOL [JSON]|batch JSON|pack [text]   engine automation CLI
#   be asmdef validate DIR [--platform P] [--define D,D] | prune DIR --entries a,b [--disabled x,y]   .asmdef scan / validate gate / reachability prune
#   be cui canvas-gpu INPUT.canvas NEW.png [tick=N] [verify]    hardware UI readback
#   be preview input STEPS.tsv | be cui input STEPS.tsv    hidden Win32 text + pointer replay
#   be cui layout FILE.bel [matrix]   preview and verify a portable workspace
#   be cui panels PROJECT/Editor [STEPS.tsv] [matrix]    check panel breakpoints
#   be cui styles PROJECT/Editor [matrix]   inspect workspace and admin CSS
#   be cui docking STEPS.tsv [matrix]   full editor layout recording
#   be status   environment + capability report
param(
    [Parameter(Position = 0)][string]$Command = "status",
    [Parameter(ValueFromRemainingArguments = $true)][string[]]$Rest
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
    "audit" {
        if(($Rest.Count -eq 3 -and $Rest[0] -ceq 'check') -or ($Rest.Count -eq 4 -and $Rest[0] -ceq 'stage')){
            $opts=@{Action=$Rest[0];Project=$Rest[1];Profile=$Rest[2]}
            if($Rest.Count -eq 4){$opts.Output=$Rest[3]}
            & "$root/tools/asset-audit.ps1" @opts
        }else{throw 'Usage: be audit check PROJECT REGION/VENDOR | stage PROJECT REGION/VENDOR NEW_DIRECTORY'}
    }
    "library" {
        $usage='Usage: be library list PACKAGE | verify PACKAGE GROUP | import PACKAGE GROUP PROJECT'
        if(!$Rest.Count -or $Rest[0] -cnotin 'list','verify','import'){throw $usage}
        $count=@{list=2;verify=3;import=4}[$Rest[0]]
        if($Rest.Count -ne $count){throw $usage}
        $options=@{Action=$Rest[0];Package=$Rest[1]}
        if($count -ge 3){$options.Group=$Rest[2]}
        if($count -eq 4){$options.Project=$Rest[3]}
        & "$root/tools/asset-library.ps1" @options
    }
    "asset" {
        $usage='Usage: be asset ensure PROJECT | verify PROJECT | resolve PROJECT ASSET_OR_GUID | refs PROJECT [ASSET_OR_GUID] | pin PROJECT [ASSET_OR_GUID] | rename PROJECT ASSET NEW_NAME | move PROJECT ASSET NEW_PATH | aseprite PROJECT ASSET [FRAME] | gltf PROJECT ASSET | obj PROJECT ASSET | tiled PROJECT ASSET'
        if(!$Rest.Count -or $Rest[0] -cnotin @('ensure','verify','resolve','refs','pin','rename','move','aseprite','gltf','obj','tiled')){throw $usage}
        $action=$Rest[0]
        if($action -ceq 'aseprite'){
            if($Rest.Count -notin 3,4){throw $usage}
            $options=@{Project=$Rest[1];Asset=$Rest[2]}
            if($Rest.Count -eq 4){$options.Frame=[int]$Rest[3]}
            & "$root/tools/aseprite-import.ps1" @options
            return
        }
        if($action -ceq 'gltf'){
            if($Rest.Count -ne 3){throw $usage}
            & "$root/tools/gltf-asset.ps1" -Project $Rest[1] -Asset $Rest[2]
            return
        }
        if($action -cin @('obj','tiled')){
            if($Rest.Count -ne 3){throw $usage}
            & "$root/tools/text-asset.ps1" -Kind $action -Project $Rest[1] -Asset $Rest[2]
            return
        }
        $expected=@{ensure=2;verify=2;resolve=3;refs=2;pin=2;rename=4;move=4}[$action]
        if($action -in 'refs','pin'){
            if($Rest.Count -notin $expected,($expected+1)){throw $usage}
        } elseif($Rest.Count -ne $expected){throw $usage}
        $options=@{Action=$action;Project=$Rest[1]}
        if($Rest.Count -ge 3 -and $action -in 'resolve','refs','pin'){$options.Source=$Rest[2]}
        if($Rest.Count -eq 4){$options.Source=$Rest[2];$options.Target=$Rest[3]}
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
    "goals" {
        if($Rest.Count -gt 1){throw 'Usage: be goals [open|all|json|pending|report]'}
        if($Rest.Count){& "$scripts/goals.ps1" -View $Rest[0]}else{& "$scripts/goals.ps1"}
    }
    "table" {
        if($Rest.Count -ne 2){throw 'Usage: be table WORKBOOK.xlsx SHEET'}
        & "$scripts/import-table.ps1" -Workbook $Rest[0] -Sheet $Rest[1]
    }
    { $_ -in 'preview','cui' } {
        if($Command -eq 'cui' -and $Rest.Count -and $Rest[0] -eq 'texture'){
            if($Rest.Count -ne 4){throw 'Usage: be cui texture INPUT.png astc|etc2|bc7 OUTPUT.ktx'}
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
        if (!$Rest.Count) { $Rest=@('auto') }
        if ($Rest -contains 'all') { throw 'be dev runs focused checks only' }
        $check=& $PSCommandPath test @Rest | ConvertFrom-Json
        [ordered]@{sync=$sync.status;head=$sync.head;syncMs=$sync.ms;check=$check} | ConvertTo-Json -Depth 5 -Compress
    }
    "agent" {
        if (!$Rest.Count) { $Rest=@('tools') }
        Invoke-BeProcess (Get-Wang) (@('run','src/AgentCli.wang','--') + $Rest) 600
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
        "usage: be <audit check PROJECT REGION/VENDOR|audit stage PROJECT REGION/VENDOR NEW_DIRECTORY|library list|verify|import ...|assetbundle pack|list|read ...|serve -Project DIR [-Mode feed|cdn|auto|static] [-Port 6570]|-Root DIR [-Port 6570]|pm [build|test|open PROJECT]|goals [open|all|json|pending|report]|table WORKBOOK.xlsx SHEET|cui texture INPUT.png FORMAT NEW.ktx|cui canvas-gpu INPUT.canvas NEW.png [tick=N] [verify]|preview|cui [panels PROJECT/Editor [STEPS.tsv] [matrix]|layout FILE.bel [matrix]|docking STEPS.tsv [matrix]|input STEPS.tsv|verify-input STEPS.tsv REPORT.json|material|model OBJ|animation OBJ CLIP|audio FILE.wav|canvas FILE.canvas|mix TRACK=FILE.wav ...] [commands...]|editor [build|smoke|project-directory]|sandbox [admin|shots|smoke]|maintain|build|build-all|sync|push|impact [SOURCE ...]|dev [SELECTOR ...]|unit SELECTOR ...|test auto/SELECTOR ...|shader [verify|lint|sources|probe]|hot [-IncludeLive] [-IncludeSchema] [-Project P]|agent tools|resources|resource URI|stats|call TOOL [JSON]|batch JSON|pack [text]|asmdef validate DIR [--platform P] [--define D,D]|asmdef prune DIR --entries a,b [--disabled x,y]|render [mode]|pack [plan] [msi]|shots|verify-shots|status>"
    }
}
