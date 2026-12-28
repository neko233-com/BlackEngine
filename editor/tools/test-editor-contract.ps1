#requires -Version 7.7
# This is a source compatibility check. Never launch editor/src/main.wang here.
param([string]$Wang=$env:WANG_EXE,[switch]$Replay,[string]$TraceDir,[switch]$Units,[switch]$Matrix,[switch]$Storage,[switch]$LayoutFiles,[switch]$Mesh,[switch]$WaveBudget,[switch]$CanvasGpu,
    [string]$PlanProject,[string]$PlanGroup,[string]$CanvasAsset,[string]$CanvasSteps,[string]$LayoutSteps,[string]$ThemeDir,[string]$LayoutFile,[string]$PanelDir)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../tools/resolve-gui.ps1"
Set-StrictMode -Version Latest
. "$PSScriptRoot/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$editor=(Get-Item -LiteralPath "$PSScriptRoot/..").FullName
$fixture="$editor/tests/headless"
$beExeSuffix=if($IsWindows){'.exe'}else{''}
if($Matrix -or $CanvasGpu){$Replay=$true}
if($TraceDir){
    $Replay=$true
    $TraceDir=[IO.Path]::GetFullPath($TraceDir,$PWD.Path)
    if(Test-Path -LiteralPath $TraceDir){throw 'Use a new directory for the contract traces'}
}
if($PanelDir -and (!$LayoutSteps -or $ThemeDir -or $LayoutFile)){throw 'PanelDir requires a dedicated layout scenario'}
if($LayoutFile -and !$LayoutSteps){throw 'LayoutFile requires a layout scenario'}
if($ThemeDir -and !$LayoutSteps){throw 'ThemeDir requires a layout scenario'}
if($LayoutSteps){
    if(!$TraceDir -or $PlanProject -or $PlanGroup -or $CanvasAsset -or $CanvasSteps){
        throw 'LayoutSteps requires a fresh TraceDir and cannot be combined with a canvas plan'
    }
    . "$PSScriptRoot/layout-plan.ps1"
    $layoutPlan=Read-BeLayoutPlan $LayoutSteps -ImportLayout:([bool]$LayoutFile) -Panels:([bool]$PanelDir)
    if($PanelDir){
        $styleFiles=Read-BeProjectStyles $PanelDir -Panels
        $layoutPlan.manifestSha256=[Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($styleFiles['panels.beui']))
    }
    if($LayoutFile){$layoutBytes=Read-BeLayoutFile $LayoutFile}
    if($ThemeDir){$styleFiles=Read-BeProjectStyles $ThemeDir}
    $layoutRuns=[Collections.Generic.List[object]]::new()
}
if($PlanProject -or $PlanGroup -or $CanvasAsset -or $CanvasSteps){
    if(!$PlanProject -or !$PlanGroup -or !$CanvasAsset -or !$CanvasSteps -or !$TraceDir -or $Matrix){
        throw 'Specify PlanProject, PlanGroup, CanvasAsset, CanvasSteps and a fresh TraceDir. Plans use 1920x1080.'
    }
    . "$PSScriptRoot/canvas-plan.ps1"
    $plan=Read-CanvasPlan $PlanProject $PlanGroup $CanvasAsset $CanvasSteps
}
function Copy-ReviewedUnits([string]$app){
    $source="$editor/tests"
    if(Test-Path -LiteralPath "$source/wang.toml"){throw 'Review test lifecycle hooks first'}
    foreach($dir in 'tools','tests'){[void][IO.Directory]::CreateDirectory("$app/$dir")}
    # Keep the reviewed list, entry checks, strict flags and result parser in
    # one place. The original runner is copied verbatim, never patched.
    $runner="$app/tools/verify-headless.ps1"
    Copy-Item -LiteralPath "$PSScriptRoot/verify-headless.ps1" -Destination $runner
    $scriptText=Get-Content -LiteralPath $runner -Raw
    if($scriptText -cnotmatch '(?m)^\$approved=@"\r?\n([a-zA-Z0-9 _\r\n-]+)\r?\n"@ -split '){
        throw 'Review the headless test allowlist format'
    }
    $reviewed=@($Matches[1].Trim() -split '\s+' | ForEach-Object { "$_.test.wang" })
    $actual=@(Get-ChildItem -LiteralPath $source -File -Force -Recurse -Filter '*.test.wang' |
        ForEach-Object { [IO.Path]::GetRelativePath($source,$_.FullName) })
    if(!$actual.Count -or (Compare-Object $reviewed $actual -CaseSensitive)){
        throw 'Unit file list changed; review before updating the headless allowlist'
    }
    foreach($file in $reviewed){
        $item=Get-Item -LiteralPath "$source/$file"
        if($item.LinkType){throw "Unexpected link in reviewed tests: $file"}
        Copy-Item -LiteralPath $item.FullName -Destination "$app/tests/$file"
    }
    # Dot-source the real workspace guard to share the existing process slots.
    '. $contractResolver' | Set-Content -LiteralPath "$app/tools/resolve-compiler.ps1"
    return $reviewed.Count
}
function Invoke-ReviewedUnits([string]$app,[int]$count){
    $contractResolver="$PSScriptRoot/resolve-compiler.ps1"
    $saved=@{}
    try {
        [void][IO.Directory]::CreateDirectory("$app/profile")
        foreach($name in 'LOCALAPPDATA','APPDATA','USERPROFILE'){
            $saved[$name]=[Environment]::GetEnvironmentVariable($name)
            [Environment]::SetEnvironmentVariable($name,"$app/profile")
        }
        "Headless GUI contract only: testing $count reviewed files, interpreter then native"
        $result=& "$app/tools/verify-headless.ps1" -Full -Wang $Wang | ConvertFrom-Json
        if(!$result.ok){
            Get-ChildItem -LiteralPath $result.logs -Filter '*.log' -File | ForEach-Object {
                Get-Content -LiteralPath $_.FullName -Tail 15
            }
            throw $result.error
        }
        if($result.files -ne $count -or !$result.interpreter -or $result.interpreter -ne $result.native -or
            $result.failed -or $result.skipped -or $result.unsupported){throw 'Incomplete GUI contract unit run'}
        $result | Select-Object files,interpreter,native,skipped,failed,unsupported | ConvertTo-Json -Compress
    } finally {
        foreach($name in $saved.Keys){[Environment]::SetEnvironmentVariable($name,$saved[$name])}
    }
}
function Test-NestedHits([Collections.Generic.List[string]]$Hits) {
    # Validate the recorded client coordinates independently of the layout model.
    $panels=@{}
    $seams='ResizeLeft','ResizeMiddle','ResizeRight','ResizeDock'
    $ids=@('HierarchyTab','Project','Console','Scene','Game','InspectorTab','viewport','GameSurface','menu:Dock')+$seams
    foreach($line in $Hits){
        $fields=$line.Split([char]9)
        $id=$fields[0]
        if($id -cnotin $ids -and $id -cnotin 'Performance','Agent','Panels'){continue}
        if($panels.ContainsKey($id)){throw "Duplicate nested hit: $id"}
        $x,$y,$w,$h=[int[]]$fields[1..4]
        $panels[$id]=@{x=$x;y=$y;w=$w;h=$h}
    }
    foreach($id in $ids){if(!$panels.ContainsKey($id)){throw "Missing nested hit: $id"}}
    $tree=$panels.HierarchyTab
    $dock=$panels.Project
    # A compact toolbar reserves equal 22 px gutters on BOTH sides.
    # Validate the live arrow against the right menu before accounting for
    # its matching left inset. Keep the original alignment tolerance.
    $start=$dock.x
    $edge=$panels.Console.x+$panels.Console.w
    $next=''
    foreach($tab in 'Performance','Agent','Panels'){
        if(!$panels.ContainsKey($tab)){
            if(!$next){$next=$tab}
            continue
        }
        $item=$panels[$tab]
        if($next -or $item.y -ne $dock.y -or $item.x -lt $edge){throw "Invalid nested tab order: $tab"}
        $edge=$item.x+$item.w
    }
    $arrows=@($Hits -cmatch '^reveal:')
    if([bool]$next -ne [bool]$arrows.Count -or $edge -gt $panels['menu:Dock'].x){throw 'Incorrect nested tab overflow'}
    if($arrows.Count){
        if($arrows.Count -ne 1){throw 'Unexpected nested tab page'}
        $id,$x,$y,$width,$height=$arrows[0].Split([char]9)
        if($id -cne "reveal:$next" -or [int]$width -ne 22 -or [int]$height -ne 32 -or
           [int]$y -ne $dock.y -or [int]$x -lt $edge -or
           [int]$x+25 -ne $panels['menu:Dock'].x){throw 'Incorrect compact tab geometry'}
        $start-=[int]$width
    }
    if([Math]::Abs($tree.x-$start) -gt 4 -or $tree.y+$tree.h -ge $dock.y -or
        $panels.Console.y -ne $dock.y -or $panels.Console.x -lt $dock.x+$dock.w){
        throw 'Expected the Project and Console tabs below Hierarchy'
    }
    if($panels.Game.x-$panels.Scene.x -lt 552 -or $panels.Scene.y -ne $panels.Game.y -or
        $panels.viewport.x+$panels.viewport.w -gt $panels.GameSurface.x){
        throw 'Expected side-by-side Scene and Game surfaces'
    }
    $horizontal=@(foreach($id in $seams){if($panels[$id].w -gt $panels[$id].h){$panels[$id]}})
    if($horizontal.Count -ne 1 -or $horizontal[0].w -lt 236 -or
        $horizontal[0].y -le $tree.y+$tree.h -or [Math]::Abs($horizontal[0].y+$horizontal[0].h-$dock.y) -gt 3 -or
        [Math]::Abs($horizontal[0].x-$tree.x) -gt 4){
        throw 'Missing horizontal splitter between Hierarchy and Project'
    }
}
function New-MeshFixture([string]$folder){
    # One GLB with two independently addressable meshes sharing vertex data.
    $positions=[single[]]@(-1,-1,-1, 1,-1,-1, 1,-1,1, -1,-1,1, 0,1,0)
    $indices=[byte[]]@(0,1,4, 1,2,4, 2,3,4, 3,0,4, 0,3,2, 0,2,1)
    $json='{"asset":{"version":"2.0"},"buffers":[{"byteLength":78}],"bufferViews":[{"buffer":0,"byteLength":60},{"buffer":0,"byteOffset":60,"byteLength":18}],"accessors":[{"bufferView":0,"componentType":5126,"type":"VEC3","count":5,"min":[-1,-1,-1],"max":[1,1,1]},{"bufferView":1,"componentType":5121,"type":"SCALAR","count":18},{"bufferView":1,"componentType":5121,"type":"SCALAR","count":3}],"meshes":[{"primitives":[{"attributes":{"POSITION":0},"indices":1}]},{"primitives":[{"attributes":{"POSITION":0},"indices":2}]}]}'
    $json=$json.PadRight(4*[int][Math]::Ceiling($json.Length/4))
    $writer=[IO.BinaryWriter]::new([IO.File]::Open("$folder/Pyramid.glb",[IO.FileMode]::CreateNew))
    try {
        foreach($word in 0x46546c67,2,($json.Length+108),$json.Length,0x4e4f534a){$writer.Write([int]$word)}
        $writer.Write([Text.Encoding]::ASCII.GetBytes($json))
        $writer.Write([int]80);$writer.Write([int]0x004e4942)
        foreach($value in $positions){$writer.Write([single]$value)}
        $writer.Write($indices);$writer.Write([int16]0)
    }finally{$writer.Dispose()}
    Copy-Item -LiteralPath "$editor/../examples/preview/beacon.obj" -Destination "$folder/Beacon.obj"
    Copy-Item -LiteralPath "$editor/../examples/preview/hover.clip" -Destination "$folder/Beacon.clip"
    [IO.File]::WriteAllText("$folder/Pyramid.clip","0,0,0,0,0`n0,1,0,0,0")
    [IO.File]::WriteAllText("$folder/Rejected.obj","v 1 2 3`nf 1 2 7")
}
function Invoke-CanvasStorageCases([string]$Base,[string]$Exe){
    $good="$Base/Canvas QA 临时工程"
    $folder="$good/assets/UI/HUD"
    $saved="$folder/Station.canvas"
    [void][IO.Directory]::CreateDirectory($folder)
    $text="BECANVAS1`t32`t20`t4`t123456`r`nbutton`t-1`t1`t2`t20`t10`tABCDEF`t-`r`n"
    [IO.File]::WriteAllText($saved,$text,[Text.UTF8Encoding]::new($false))
    $hash=(Get-FileHash -LiteralPath $saved -Algorithm SHA256).Hash
    Invoke-BeProcess $Exe @($good) 45
    if((Get-FileHash -LiteralPath $saved).Hash -ne $hash -or
        @(Get-ChildItem -LiteralPath $good -Force -Recurse).Count -ne 4){
        throw 'Canvas round trip changed the original bytes or left extra entries'
    }
    foreach($case in 'missing-folder','missing-file','empty','invalid','oversize','encoding','hardlink','junction'){
        $root="$Base/canvas-$case"
        $path="$root/assets/UI/HUD/Station.canvas"
        [void][IO.Directory]::CreateDirectory("$root/assets")
        if($case -notin 'missing-folder','junction'){[void][IO.Directory]::CreateDirectory("$root/assets/UI/HUD")}
        try {
            switch($case){
                'empty' {[IO.File]::WriteAllText($path,'')}
                'invalid' {[IO.File]::WriteAllText($path,$text.Replace('button','script'))}
                'oversize' {[IO.File]::WriteAllText($path,('x'*32769))}
                'encoding' {[IO.File]::WriteAllBytes($path,[byte[]](0xff,0xfe,0x80))}
                'hardlink' {New-Item -ItemType HardLink -Path $path -Target $saved | Out-Null}
                'junction' {if($IsWindows){New-Item -ItemType Junction -Path "$root/assets/UI" -Target "$good/assets/UI" | Out-Null}else{New-Item -ItemType SymbolicLink -Path "$root/assets/UI" -Target "$good/assets/UI" | Out-Null}}
            }
            $missing=$case -in 'missing-folder','missing-file'
            if(!$missing){$before=(Get-FileHash -LiteralPath $path).Hash}
            Invoke-BeProcess $Exe @($root,'reject') 30
            if((Get-FileHash -LiteralPath $saved).Hash -ne $hash -or
                (!$missing -and (Get-FileHash -LiteralPath $path).Hash -ne $before)){
                throw "Rejected canvas changed source bytes for $case"
            }
            if($case -eq 'missing-folder'){
                if(@(Get-ChildItem -LiteralPath "$root/assets" -Force).Count){throw 'Canvas recreated an absent folder'}
            }else{
                $expected=if($missing){0}else{1}
                if(@(Get-ChildItem -LiteralPath "$root/assets/UI/HUD" -Force).Count -ne $expected){
                    throw "Canvas created unexpected files for $case"
                }
            }
            if(Test-Path -LiteralPath "$root/Editor"){throw "Canvas touched editor metadata for $case"}
        } finally {
            # Release only the fixture links, before the run lease sweep.
            if($case -eq 'junction' -and [IO.Directory]::Exists("$root/assets/UI")){
                [IO.Directory]::Delete("$root/assets/UI")
            }
            if($case -eq 'hardlink'){[IO.File]::Delete($path)}
        }
    }
}
function Test-ReplayLog([string]$log,[switch]$Sprites,[int]$clientW=1920,[int]$clientH=1080){
    $expected='variables','themed','split','removed','stats','layout','default','columns','overview','dashboard','adminrows','admincolumns','nested','debug','extensions','scoped','container','rejected','quality','query','waveform','invalidwav','mono','orbit','rootmotion','canvastilt','canvasdesign','canvasfx','groups','grouped','edgeguide','edgepicker','placement','layoutsteps','importlayout','meters','breakpoint','designer','tracks'
    $snapshot=$null
    $canvasReport=$null
    if($Sprites){$expected='atlas','spritecolumns','night','builtin','spritequery','sound','geometry','wireframe','canvasortho','canvaslayout','canvasstars','tools','noaudio','sized','builder','emptytracks'}
    if($CanvasGpu){
        $marker=if($Sprites){'canvaslayout'}else{'canvasdesign'}
        $expected=@(foreach($item in $expected){$item;if($item -eq $marker){$marker.Replace('canvas','gpu')}})
    }
    $frame=0;$events=0;$passed=$false;$phase='idle'
    $draw=[Collections.Generic.List[string]]::new()
    $hits=[Collections.Generic.List[string]]::new()
    foreach($line in [IO.File]::ReadLines($log)){
        if($phase -eq 'idle'){
            if($passed){throw 'Unexpected output after replay completion'}
            if($line -cmatch '^@event '){$events++}
            elseif($line -cmatch '^@canvas (.+)$' -and !$canvasReport){
                $canvasReport=$Matches[1]
                $data=ConvertFrom-Json -InputObject $canvasReport
                if($data.render.error -or ($CanvasGpu -and ($data.render.backend -cne 'wgl' -or !$data.render.renderer -or
                    $data.render.opens -ne 1 -or $data.render.drawCalls -ne 1 -or $data.render.frames -ne $data.render.readbacks)) -or
                    (!$CanvasGpu -and $data.render.backend -cne 'software')){throw 'Unexpected canvas device'}
                if($data.dirty -or $data.conflict -or $data.error -or $data.reloads -ne 1 -or $data.layers -ne 18 -or
                   $data.textureHash -cnotmatch '^-?[0-9]+$' -or $data.gesture -or $data.undo -or $data.redo){
                    throw "Bad canvas reload state $canvasReport"
                }
            }
            elseif($line -cmatch '^@state (.+)$' -and !$snapshot -and $frame -eq $expected.Count){
                $snapshot=$Matches[1]
                $state=ConvertFrom-Json -InputObject $snapshot
                if(!$Sprites -and (($state.audioSnapshot | ConvertTo-Json -Depth 6 -Compress) -cne $mixJson)){
                    throw 'Audio monitor and probe differ'
                }
                $template=if($Sprites){'demo2d'}else{'demo3d'}
                if($state.schema -cne 'blackengine.debug/1' -or $state.template -cne $template -or
                    !$state.panelsValid -or $state.panelCount -ne 2 -or $state.sceneDirty -or $state.gameDirty -or $state.playing -or $state.width -ne $clientW -or $state.height -ne $clientH -or
                    $state.sceneRevision.Length -ne 64 -or $state.gameRevision.Length -ne 64 -or
                    ($Sprites -and ($state.toolGroups.Dock2 -cne 'Panels' -or $state.pane -cne 'Panels')) -or
                    (!$Sprites -and (!$state.custom -or $state.pane -cne 'Console' -or $state.panels.Scene.x -ge $state.panels.Game.x -or
                        $state.toolGroups.Dock -cne 'Project' -or $state.toolGroups.Dock1 -cne 'Console' -or
                        $state.panels.Dock1.y -le $state.panels.Inspector.y+$state.panels.Inspector.h))){
                    throw "Unexpected debug snapshot: $snapshot"
                }
            }
            elseif($line -cmatch '^@pass ([1-9][0-9]*)$'){$passed=$true}
            elseif($line -cmatch '^@frame ([a-z]+)$' -and $frame -lt $expected.Count -and $Matches[1] -ceq $expected[$frame]){
                $name=$expected[$frame];$draw.Clear();$hits.Clear();$phase='drawing'
            }else{throw "Unexpected replay output: $line"}
        }elseif($phase -eq 'drawing'){
            if($line -ceq '@hits'){$phase='hits'}else{$draw.Add($line)}
        }elseif($line -ceq '@end'){
            if($draw.Count -lt 60 -or $draw[0] -cne "size`t$clientW`t$clientH" -or $hits.Count -lt 15){throw "Incomplete frame: $name"}
            if($name -in 'canvasortho','canvastilt'){
                foreach($action in 'preview','ortho','perspective','cover','reset','reload','close','edit'){
                    if(!($hits -cmatch "^canvas:$action\t")){throw "Missing canvas control $action"}
                }
            }
            if($name -in 'canvasfx','canvasstars'){
                foreach($action in 'particles','prev','next','play','rewind','blend','field:count','field:size','field:alpha','field:dx','field:dy','field:period','field:seed'){
                    if(!($hits -cmatch "^cd:$action\t")){throw "Missing particle editor control $action"}
                }
            }
            if($name -in 'canvasdesign','canvaslayout'){
                foreach($action in 'upgrade','save','close','undo','board','pan','snap','row:9','drag:9','field:x','field:color','field:radius'){
                    if(!($hits -cmatch "^cd:$action\t")){throw "Missing designer control $action"}
                }
            }
            if($name -eq 'importlayout' -and (!($hits -cmatch '^ImportReload\t') -or !($hits -cmatch '^ImportApply\t') -or !($hits -cmatch '^ImportCancel\t') -or
                !($draw -cmatch '\tLoad workspace layout$'))){throw 'Missing layout review controls'}
            if($name -eq 'layoutsteps' -and (!($hits -cmatch '^pick12\t') -or !($draw -cmatch '\tCtrl\+Alt\+Y$'))){
                throw 'Missing layout history controls'
            }
            if($name -eq 'edgeguide' -and (!($draw -cmatch '\tRelease to dock +[0-9]+ × [0-9]+ +Esc$') -or
                !($draw -cmatch "^box\t.*\t$(0xacd5f8)$"))){throw 'Missing workspace guide or release dimensions'}
            if($name -eq 'edgepicker' -and (!($hits -cmatch '^DockGroup\t') -or
                !($draw -cmatch '\tWorkspace bottom edge$'))){throw 'Missing workspace edge placement for group'}
            if($name -eq 'placement' -and (!($hits -cmatch '^pick0\t') -or !($draw -cmatch '\tInsert before .*Console$'))){
                throw 'Missing keyboard docking target'
            }
            if($name -in 'tracks','emptytracks'){
                if(!($draw -cmatch '\tAudio snapshot$') -or !($draw -cmatch '\tOpen audio monitor$')){throw 'Missing audio preset'}
                if($Sprites){
                    if(@($draw -cmatch '\t—$').Count -lt 14){throw 'Absent readings presented as zero'}
                }else{
                    $master=$mixSnapshot.tracks.master
                    if(!($draw -cmatch "\t$($master.left) · $($master.right)$")){throw 'Master peak mismatch'}
                }
            }
            if($name -in 'breakpoint','sized'){
                foreach($id in 'pd:resize:w','pd:resize:h','pd:resize:both','pd:size:w','pd:size:h','pd:reload'){
                    if(@($hits -cmatch "^$id\t").Count -ne 1){throw "Missing preview control $id"}
                }
                if(!($draw -cmatch '\t380$') -or !($draw -cmatch '\t435$') -or !($draw -cmatch '\tReview status$')){
                    throw 'Missing preview dimensions or unsaved title'
                }
            }
            if($name -in 'designer','builder'){
                foreach($id in 'pd:save','pd:close','pd:apply','pd:drag:0','pd:select:1','pd:preview:1','pd:title','pd:add:metric','pd:nextvalue'){
                    if(@($hits -cmatch "^$id\t").Count -ne 1){throw "Missing $id in panel designer"}
                }
                if(!($draw -cmatch '\tReview status$')){throw 'Missing edited caption'}
            }
            if($name -in 'meters','noaudio'){
                foreach($id in 'MonitorBack','MonitorReload','MonitorCopy','MonitorClose','MonitorPanel','MonitorBackdrop'){
                    if(@($hits -cmatch "^$id\t").Count -ne 1){throw "Missing $id in audio diagnostics"}
                }
                if($name -eq 'meters'){
                    foreach($id in 'MonitorTimeline','MonitorPrev','MonitorNext'){
                        if(@($hits -cmatch "^$id\t").Count -ne 1){throw "Missing $id in audio timeline"}
                    }
                    foreach($key in 'bgm','sfx','narration','voice','master'){
                        foreach($side in 'left','right'){
                            $value=$mixSnapshot.tracks[$key][$side]
                            if(!($draw -cmatch "\t$value$")){throw "Missing $key $side peak $value"}
                        }
                    }
                }elseif(!($draw -cmatch '\tNo audio snapshot loaded$')){throw 'Expected an empty snapshot'}
            }
            if($name -ceq 'tools'){
                foreach($id in 'br:search','LogSearch','ResizeExtra1','ResizeExtra2','menu:Dock','menu:Dock1','menu:Dock2'){
                    if(@($hits -cmatch "^$id\t").Count -ne 1){throw "Expected one $id in $name"}
                }
                if(!($hits -cmatch '^ext:')){throw 'Missing third tool group'}
            }
            if($name -in 'groups','grouped'){
                foreach($id in 'Console','LogSearch','ResizeExtra1','menu:Dock','menu:Dock1'){
                    if(@($hits -cmatch "^$id\t").Count -ne 1){throw "Expected one $id in $name"}
                }
                if($name -eq 'groups' -and !($hits -cmatch '^br:search\t')){throw 'Missing simultaneous Project and Console input'}
                if($name -eq 'grouped' -and !($hits -cmatch '^ext:')){throw 'Missing extension next to Console'}
            }
            if($name -ceq 'nested'){Test-NestedHits $hits}
            if($name -ceq 'variables'){
                if(!($draw -cmatch "\t$(0xbdedff)\t$(0x234b60)\tAssets$") -or
                   !($draw -cmatch "^box\t.*\t$(0x2463b9)$")){throw 'Missing named toolbar or transport styles'}
            }
            if($name -ceq 'dashboard'){
                if(!($draw -cmatch "\t$(0x0c6961)\t$(0xe4f7f2)\t") -or
                   !($hits -cmatch '^prefs:CardBuild\t')){throw 'Missing scoped active dashboard card'}
            }
            if($name -in 'adminrows','admincolumns'){
                $cardWidth=if($name -eq 'adminrows'){642}else{206}
                if(@($hits -cmatch "^prefs:Card\w+\t\d+\t\d+\t$cardWidth\t").Count -ne 4){throw "Unexpected dashboard tracks in $name"}
            }
            if($name -ceq 'container'){
                if(!($draw -cmatch "\t$(0x195697)\tDiagnostics$") -or !($hits -cmatch '^ext:\d+:checktools\t')){
                    throw 'Missing responsive extension focus'
                }
            }
            if($name -ceq 'scoped'){
                if(!($draw -cmatch "\t$(0xf0f6ff)\t$(0x303c4d)\tdemo3d$") -or
                   !($hits -cmatch '^ext:\d+:checktools\t')){throw 'Missing scoped panel reflow'}
            }
            if($name -eq 'themed'){
                foreach($tab in 'Scene','Game'){
                    if(!($draw -cmatch "\t$(0xe4f2ff)\t$(0x1e3558)\t${tab}$")){throw "Missing themed tab $tab"}
                }
            }
            if($name -ceq 'extensions'){
                $bg=if($clientW -ge 2500){0x223c39}else{0x263544}
                if(!($draw -cmatch "\t$(0xe4f2ff)\t$bg\tdemo3d$")){throw 'Responsive metric style or template missing'}
            }
            if($name -ceq 'rejected' -and (($hits -cmatch '^ext:\d+:') -or !($draw -cmatch '\tInvalid panel file$'))){
                throw 'Invalid revision must disable project actions and show a warning'
            }
            if($name -ceq 'quality' -and !($hits -cmatch '^ext:\d+:open_log\t')){throw 'Missing Console action'}
            if($name -ceq 'builtin' -and !($draw -cmatch '\tdemo2d$')){throw 'Built-in workspace template missing'}
            if($name -in 'waveform','mono','sound'){
                if(!($hits -cmatch '^wav:wave\t') -or !($hits -cmatch '^wav:play\t') -or $hits -cmatch '^wav:stop\t'){
                    throw "Missing waveform or unexpected playback in $name"
                }
                $isStereo=$name -ne 'mono'
                if(!($draw -cmatch "\t$(0x7bc3ff)$") -or $isStereo -ne [bool]($draw -cmatch "\t$(0x69d6bb)$") -or
                    $isStereo -ne [bool]($hits -cmatch '^wav:loop\t')){throw "Invalid audio channels or loop in $name"}
            }
            if($name -eq 'invalidwav' -and (($hits -cmatch '^wav:(wave|play)\t') -or !($hits -cmatch '^wav:reload\t'))){
                throw 'Invalid audio still exposes a playback target'
            }
            if($Sprites -and $name -in 'atlas','night'){
                $id=if($name -eq 'atlas'){2}else{3}
                if(!($draw -match "^sprite\t.*\t$id$") -or !($draw -match '^sprite\t.*\t4$')){
                    throw "Missing atlas or game preview in $name"
                }
            }
            if($TraceDir){
                [IO.File]::WriteAllLines("$base/$name.tsv",$draw)
                [IO.File]::WriteAllLines("$base/$name.hits.tsv",$hits)
            }
            $frame++;$phase='idle'
        }else{
            $fields=$line.Split([char]9)
            if($fields.Count -ne 5 -or !$fields[0]){throw "Malformed hit in $name (record $line)"}
            $x,$y,$width,$height=[int[]]$fields[1..4]
            if($x -lt 0 -or $y -lt 0 -or $width -lt 1 -or $height -lt 1 -or $x+$width -gt $clientW -or $y+$height -gt $clientH){
                throw "Hit outside $name (record $line)"
            }
            $hits.Add($line)
        }
    }
    if(!$snapshot -or !$canvasReport -or !$passed -or !$events -or $frame -ne $expected.Count -or $phase -ne 'idle'){throw 'Incomplete headless replay'}
    if($TraceDir){
        $output=$TraceDir
        if($clientW -ne 1920){$output=Join-Path $TraceDir "${clientW}x${clientH}"}
        if(!$Sprites){[void](New-Item -ItemType Directory -Path $output)}
        [IO.File]::WriteAllText("$output/$template.canvas.jsonl",$canvasReport+"`n")
        [IO.File]::WriteAllText("$output/$template.jsonl",$snapshot+"`n")
        foreach ($name in $expected) {
            Copy-Item -LiteralPath "$base/$name.tsv","$base/$name.hits.tsv" -Destination $output
        }
    }
    "Headless GUI contract replay ${clientW}x${clientH}: $frame frames, $events events"
}
$reuseLayout=$LayoutSteps -and !($Units -or $Mesh -or $Storage -or $LayoutFiles -or $WaveBudget -or $CanvasGpu)
$replayLease=$null
$replayCache='uncached'
$run=New-BeRunCache
try {
    $base=$run.FullName
    $app="$base/app"
    & "$PSScriptRoot/stage-canvas.ps1" -Destination $base
    foreach($folder in 'app/src','gui/src'){
        [void][IO.Directory]::CreateDirectory("$base/$folder")
    }
    if ($reuseLayout) {
        . "$PSScriptRoot/replay-cache.ps1"
        Copy-BeReplayInputs $base $editor
        $manifest=Get-Content -Raw -LiteralPath "$base/inputs/editor/wang.toml"
    } else { $manifest=Get-Content -Raw -LiteralPath "$editor/wang.toml" }
    if($manifest -match '(?m)^\s*\[build'){
        throw 'Review the editor dependencies before running the GUI contract check.'
    }
    $packages=if ($reuseLayout) { '../packages' } else { [IO.Path]::GetRelativePath($app,"$editor/../packages").Replace('\','/') }
    (ConvertTo-BeGuiPath -Manifest $manifest -Path '../gui').Replace('../packages/',"$packages/") |
        Set-Content -LiteralPath "$app/wang.toml"
    @'
[package]
name = "headless-gui-contract"
version = "0.1.0"
entry = "src/Gui.wang"
'@ | Set-Content -LiteralPath "$base/gui/wang.toml"
    Copy-Item -LiteralPath "$fixture/contract/Gui.wang" -Destination "$base/gui/src/Gui.wang"
    Copy-Item -LiteralPath "$fixture/Backend.wang" -Destination "$base/gui/src/Backend.wang"
    Get-ChildItem -LiteralPath "$editor/src" -File -Filter '*.wang' | Copy-Item -Destination "$app/src"
    # Freeze replay drivers alongside the sources before the dual suite runs.
    if($Replay){
        foreach($name in 'Replay','Pointer','ViewProjection','LayoutDialog'){
            Copy-Item -LiteralPath "$fixture/$name.wang" -Destination "$base/$name.wang"
        }
    }
    if($Units){$fileCount=Copy-ReviewedUnits $app}
    if($Mesh){
        [void][IO.Directory]::CreateDirectory("$app/tests")
        Copy-Item -LiteralPath "$editor/tests/MeshGlb.wang" -Destination "$app/tests"
    }
    if($Storage -or $LayoutFiles){
        [void][IO.Directory]::CreateDirectory("$app/tests")
        Copy-Item -LiteralPath "$editor/tests/LayoutFile.wang" -Destination "$app/tests"
    }
    if($Storage){
        [void][IO.Directory]::CreateDirectory("$app/tests")
        Copy-Item -LiteralPath "$editor/tests/PanelStorage.wang" -Destination "$app/tests"
        Copy-Item -LiteralPath "$editor/tests/CanvasStorage.wang" -Destination "$app/tests"
        Copy-Item -LiteralPath "$editor/tests/LayoutStorage.wang" -Destination "$app/tests"
        Copy-Item -LiteralPath "$editor/tests/layout_storage.ps1" -Destination $base
    }
    if ($reuseLayout) {
        New-BeReplayStage $base
        $replayKey=''
        try {
            $replayKey=Get-BeReplayKey $base $Wang
            $replayLease=Open-BeReplayCopy $base $replayKey
            if ($replayLease) { $replayCache='hit' }
        } catch { Write-Verbose "Replay cache lookup unavailable: $_" }
    }
    Push-Location -LiteralPath $app
    try {
        if (!$replayLease) {
            'Checking full editor sources against the headless GUI contract only'
            # Path dependencies are outside the application's ownership check.
            Invoke-BeProcess $Wang @('check',"$base/gui/src/Gui.wang",'--ownership') 120
            Invoke-BeProcess $Wang @('check','src/main.wang','--ownership') 120
        }
        if($Storage -or $LayoutFiles){
            . "$PSScriptRoot/layout-file-cases.ps1"
            Invoke-BeBuildBin -Wang $Wang -Entry 'tests/LayoutFile.wang' -OutDir "$base/layoutfile" -Root $app -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 240
            Invoke-BeLayoutFileCases $base "$base/layoutfile/BlackEngine-Editor$beExeSuffix"
        }
        if($Units){Invoke-ReviewedUnits $app $fileCount}
        if($Mesh){
            Invoke-BeBuildBin -Wang $Wang -Entry 'tests/MeshGlb.wang' -OutDir "$base/meshcheck" -Root $app -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 240
            Invoke-BeProcess "$base/meshcheck/BlackEngine-Editor$beExeSuffix" @() 45
        }
        if($Storage){
            Invoke-BeBuildBin -Wang $Wang -Entry 'tests/CanvasStorage.wang' -OutDir "$base/canvastest" -Root $app -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 240
            Invoke-CanvasStorageCases $base "$base/canvastest/BlackEngine-Editor$beExeSuffix"
            Invoke-BeBuildBin -Wang $Wang -Entry 'tests/PanelStorage.wang' -OutDir "$base/paneltest" -Root $app -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 180
            $panelExe="$base/paneltest/BlackEngine-Editor$beExeSuffix"
            $panelRoot="$base/Panel QA 临时工程"
            [void][IO.Directory]::CreateDirectory($panelRoot)
            $catalog=[IO.Directory]::CreateDirectory("$base/catalog").FullName
            [void][IO.Directory]::CreateDirectory("$catalog/assets/music")
            [IO.File]::WriteAllText("$catalog/assets/music/test.wav",'stub')
            [IO.File]::WriteAllText("$catalog/assets/test.glb",'stub')
            [IO.File]::WriteAllText("$catalog/assets/test.png",'stub')
            $inventory=@(Invoke-BeProcess $panelExe @($catalog,'library') 45 | ConvertFrom-Json)
            $report=$inventory[-1]
            if($inventory.Count -ne 2 -or $report.partial -or $report.files.Count -ne 3 -or
                $report.index.entries -ne 3 -or $report.index.added -ne 3 -or $report.index.pending -lt 1 -or
                ($report.files | Where-Object kind -eq 'audio').tags -ne '音乐,片头' -or
                '2d' -notin $report.files.kind -or '3d' -notin $report.files.kind){
                throw "Incorrect production library: $($report.files | ConvertTo-Json -Compress)"
            }
            'production: verified recursive library, categories, tags and stale edit rejection'
            Invoke-BeProcess $panelExe @($panelRoot) 45
            if(@(Get-ChildItem -LiteralPath "$panelRoot/Editor" -Force).Count -ne 1){throw 'Panel storage left temporary files'}
            $saved="$panelRoot/Editor/panels.beui"
            $panelHash=(Get-FileHash -LiteralPath $saved).Hash
            foreach($case in 'invalid','oversize','encoding','hardlink','junction'){
                $root="$base/panel-$case"
                $path="$root/Editor/panels.beui"
                [void][IO.Directory]::CreateDirectory($root)
                if($case -ne 'junction'){[void][IO.Directory]::CreateDirectory("$root/Editor")}
                switch($case){
                    'invalid' {[IO.File]::WriteAllText($path,'not a manifest')}
                    'oversize' {[IO.File]::WriteAllText($path,('x'*65537))}
                    'encoding' {[IO.File]::WriteAllBytes($path,[byte[]](0xff,0xfe,0x80))}
                    'hardlink' {New-Item -ItemType HardLink -Path $path -Target $saved | Out-Null}
                    'junction' {if($IsWindows){New-Item -ItemType Junction -Path "$root/Editor" -Target "$panelRoot/Editor" | Out-Null}else{New-Item -ItemType SymbolicLink -Path "$root/Editor" -Target "$panelRoot/Editor" | Out-Null}}
                }
                try {
                    $old=(Get-FileHash -LiteralPath $path).Hash
                    Invoke-BeProcess $panelExe @($root,'reject') 30
                    if((Get-FileHash -LiteralPath $path).Hash -ne $old -or (Get-FileHash -LiteralPath $saved).Hash -ne $panelHash){throw "Changed rejected panel $case"}
                } finally {
                    if($case -eq 'junction'){[IO.Directory]::Delete("$root/Editor")}
                    if($case -eq 'hardlink'){[IO.File]::Delete($path)}
                }
            }
            Invoke-BeBuildBin -Wang $Wang -Entry 'tests/LayoutStorage.wang' -OutDir "$base/bin" -Root $app -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
            Invoke-BeProcess ([Environment]::ProcessPath) @('-NoProfile','-NonInteractive','-File',"$base/layout_storage.ps1",'-RunCases') 180
        }
        if($WaveBudget){
            [void][IO.Directory]::CreateDirectory("$app/tests/headless")
            Copy-Item -LiteralPath "$fixture/WaveBudget.wang" -Destination "$app/tests/headless"
            Invoke-BeBuildBin -Wang $Wang -Entry 'tests/headless/WaveBudget.wang' -OutDir "$base/budget" -Root $app -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 180
            Invoke-BeProcess "$base/budget/BlackEngine-Editor$beExeSuffix" @() 45
        }
        if(!$Replay){return}
        if (!$replayLease) {
            if ($reuseLayout) {
                Set-Location -LiteralPath "$base/recording"
            } else {
                $manifest=Get-Content -Raw -LiteralPath "$app/wang.toml"
                $manifest.Replace('"BlackEngine-Editor"','"EditorReplay"') | Set-Content -LiteralPath "$app/wang.toml"
                foreach($name in 'Replay','Pointer','ViewProjection','LayoutDialog'){
                    $target=if($name -eq 'Replay'){'main'}else{$name}
                    Copy-Item -LiteralPath "$base/$name.wang" -Destination "$app/src/$target.wang"
                }
            }
            Invoke-BeBuildBin -Wang $Wang -Entry 'src/main.wang' -OutDir "$base/bin" -Root $app -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
            if ($reuseLayout -and $replayKey) {
                try {
                    if ($replayKey -ceq (Get-BeReplayKey $base $Wang) -and (Save-BeReplayCopy $base $replayKey)) {
                        $replayCache='built'
                    }
                } catch { Write-Verbose "Replay cache not saved: $_" }
            }
        }
    } finally { Pop-Location }
    $project="$base/fixture"
    foreach($folder in 'fixture/src','fixture/assets','profile'){[void][IO.Directory]::CreateDirectory("$base/$folder")}
    'temporary EditorReplay fixture' | Set-Content -LiteralPath "$project/replay-only.txt"
    if(!$PanelDir){
        if($ThemeDir){
            [void][IO.Directory]::CreateDirectory("$project/Editor")
            Copy-Item -LiteralPath "$editor/examples/Panels/Editor/panels.beui" -Destination "$project/Editor"
        }else{Copy-Item -LiteralPath "$editor/examples/Panels/Editor" -Destination "$project/Editor" -Recurse}
    }
    Copy-Item -LiteralPath "$editor/examples/Styles" -Destination "$project/theme-variables" -Recurse
    foreach($case in 'good','bad','large','bytes','empty'){
        [void][IO.Directory]::CreateDirectory("$project/theme-$case/Editor")
    }
    @'
/* Project variables override the editor's own tab colors and corners. */
:root { --round:12px; --panel:#1e3558; }
#Scene.tab, #Game.tab {
    background:var(--panel); border-radius:var(--round); color:var(--scene-ink, #e4f2ff);
}
'@ | Set-Content -LiteralPath "$project/theme-good/Editor/theme.css"
    "BEPANEL1`npanel`tunsafe`tTitle`tTitle`nbutton`trun`tRun`tRun`tRun" | Set-Content -LiteralPath "$project/theme-bad/Editor/panels.beui"
    ':root { --panel:#000; } .tab { bogus:0; }' | Set-Content -LiteralPath "$project/theme-bad/Editor/theme.css"
    [IO.File]::WriteAllText("$project/theme-large/Editor/theme.css",('.tab { color:#000; }' + (' ' * 49152)))
    [IO.File]::WriteAllBytes("$project/theme-bytes/Editor/theme.css",[byte[]](0xff,0xfe,0x80))
    [IO.File]::WriteAllText("$project/theme-empty/Editor/theme.css",'')
    '{"format":"blackengine.project/1","name":"UI Replay","template":"demo3d","scene":"assets/main.scene","entry":"src/main.wang","graph":"assets/game.graph.json"}' | Set-Content -LiteralPath "$project/blackengine.project.json"
    '{"format":"be.game/1","title":"UI Replay","speed":1,"palette":0,"width":1920,"height":1080}' | Set-Content -LiteralPath "$project/game.settings.json"
    '{}' | Set-Content -LiteralPath "$project/assets/game.graph.json"
    '// replay fixture only' | Set-Content -LiteralPath "$project/src/main.wang"
    Copy-Item -LiteralPath "$fixture/main.scene" -Destination "$project/assets/main.scene"
    if($PlanProject){
        Invoke-CanvasPlan $plan $base $project $TraceDir -Hardware:$CanvasGpu
        return
    }
    $sprites="$base/sprites"
    & "$editor/../tools/templates.ps1" -Action Create -Id demo2d -Project $sprites -ScenePreset gameplay | Out-Null
    'temporary EditorReplay fixture' | Set-Content -LiteralPath "$sprites/replay-only.txt"
    $original=(Get-FileHash -LiteralPath "$sprites/assets/main.scene").Hash
    foreach ($leaf in 'sprites.png','sprites-night.png','preview.png') {
        $asset="$editor/../assets/$leaf"
        if ($leaf -eq 'preview.png') { $asset="$editor/../templates/previews/sprites.png" }
        if ((Get-FileHash -LiteralPath "$sprites/assets/$leaf").Hash -ne (Get-FileHash -LiteralPath $asset).Hash) {
            throw "Unexpected fixture asset $leaf"
        }
    }
    . "$editor/../scripts/wave-fixture.ps1"
    Write-WaveFixture "$project/assets/Signal.WAV" 2
    Write-WaveFixture "$project/assets/Mono.wav" 1
    Copy-Item -LiteralPath "$project/assets/Signal.WAV" -Destination "$sprites/assets/Signal.WAV"
    [IO.File]::WriteAllText("$project/assets/Broken.wav",('not PCM ' * 8))
    $wavHash=(Get-FileHash -LiteralPath "$project/assets/Signal.WAV").Hash
    $mixFrames=@(& "$editor/../scripts/mix.ps1" -JsonLines -Commands @(
        "project=$project","bgm=$project/assets/Mono.wav","sfx=$project/assets/Signal.WAV",
        "narration=$project/assets/Mono.wav","voice=$project/assets/Mono.wav",
        "voice=$project/assets/Mono.wav","mic=$project/assets/Mono.wav","seek=100","span=500","out=$base/result.wav"))
    if($mixFrames.Count -ne 25){throw 'Missing diagnostic blocks'}
    $mixJson=$mixFrames[0]
    $mixSnapshot=ConvertFrom-Json -InputObject $mixJson -AsHashtable
    if($mixSnapshot.talkers -ne 2 -or !$mixSnapshot.ducking -or $mixSnapshot.tracks.master.left -ne 32768){
        throw 'Expected two simultaneous talkers over ducked music and an overloaded master'
    }
    [IO.File]::WriteAllText("$project/theme-bad/Editor/audio-monitor.json",'{"schema":"blackengine.audio/1","owner":1}')
    New-MeshFixture "$project/assets"
    New-MeshFixture "$sprites/assets"
    $canvas="$editor/../examples/preview/Station.canvas"
    $canvasHash=(Get-FileHash -LiteralPath $canvas).Hash
    foreach($fixtureRoot in $project,$sprites){
        Copy-Item -LiteralPath $canvas -Destination "$fixtureRoot/assets"
        [IO.File]::WriteAllText("$fixtureRoot/assets/Faulty.canvas","BECANVAS1")
    }
    if($LayoutSteps){[void](New-Item -ItemType Directory -Path $TraceDir -ErrorAction Stop)}
    $screens=@('1920x1080')
    if($Matrix){$screens+='2560x1440','3840x2088'}
    foreach($screen in $screens){
        $clientW,$clientH=$screen.Split('x')
        foreach($mode in 'themes','sprites'){
            # Each replay edits its own panel file. Never share a draft between resolutions.
            $source=if($mode -eq 'sprites'){$sprites}else{$project}
            $path="$base/play-$screen-$mode"
            Copy-Item -LiteralPath $source -Destination $path -Recurse
            $expectedHash=if($mode -eq 'sprites'){$original}else{(Get-FileHash -LiteralPath "$fixture/main.scene").Hash}
            $profile=[IO.Directory]::CreateDirectory("$base/profile/$screen-$mode")
            $log="$base/$screen-$mode.log"
            $saved=@{}
            Push-Location -LiteralPath $base
            try {
                foreach($name in 'LOCALAPPDATA','APPDATA','USERPROFILE'){
                    $saved[$name]=[Environment]::GetEnvironmentVariable($name)
                    [Environment]::SetEnvironmentVariable($name,$profile.FullName)
                }
                $arguments=@($path,$clientW,$clientH,$mode)
                if($LayoutSteps){
                    if($ThemeDir -or $PanelDir){
                        # Only bounded data files. Project toolbar actions and scripts stay out of the fixture.
                        [void][IO.Directory]::CreateDirectory("$path/Editor")
                        if($ThemeDir){Copy-Item -LiteralPath "$editor/examples/Styles/Editor/toolbar.beui" -Destination "$path/Editor"}
                        foreach($key in $styleFiles.Keys){[IO.File]::WriteAllBytes("$path/Editor/$key",$styleFiles[$key])}
                    }
                    if($LayoutFile){[IO.File]::WriteAllBytes("$path/import.bel",$layoutBytes)}
                    [IO.File]::WriteAllText("$path/layout.tsv",$layoutPlan.body)
                    $arguments[3]=if($PanelDir){'panel-plan'}else{'layout-plan'}
                }
                if($CanvasGpu){$arguments+='canvas-gpu'}
                Invoke-BeProcess "$base/bin/EditorReplay$beExeSuffix" $arguments 120 -SlotWaitSeconds 8 |
                    Set-Content -LiteralPath $log -Encoding utf8
                if($PanelDir -and (Get-FileHash -LiteralPath "$path/Editor/panels.beui").Hash -ne $layoutPlan.manifestSha256){
                    throw "Panel document changed during inspection"
                }
                if((Get-FileHash -LiteralPath "$path/assets/main.scene").Hash -ne $expectedHash){throw "Scene modified in $screen $mode"}
                if((Get-FileHash -LiteralPath "$path/assets/Station.canvas").Hash -ne $canvasHash){throw 'Inspector changed the canvas asset'}
                if((Get-FileHash -LiteralPath "$path/assets/Signal.WAV").Hash -ne $wavHash){throw 'Inspector changed the WAV source'}
                foreach($name in 'Beacon.obj','Beacon.clip','Pyramid.glb','Pyramid.clip','Rejected.obj'){
                    if((Get-FileHash -LiteralPath "$path/assets/$name").Hash -ne (Get-FileHash -LiteralPath "$source/assets/$name").Hash){throw "Inspector changed $name"}
                }
                if($LayoutSteps){
                    $template=if($mode -eq 'sprites'){'demo2d'}else{'demo3d'}
                    $layoutRuns.Add((Export-BeLayoutRun $layoutPlan $log "$TraceDir/$screen-$template" $template $clientW $clientH))
                }else{Test-ReplayLog $log -Sprites:($mode -eq 'sprites') -clientW $clientW -clientH $clientH}
            } catch {
                if(Test-Path -LiteralPath $log){
                    Get-Content -LiteralPath $log -Tail 12
                    Select-String -LiteralPath $log -Pattern '^(wang:|panic|error:|assertion failed|runtime error)' | Select-Object -Last 4 -ExpandProperty Line
                }
                throw
            } finally {
                foreach($name in $saved.Keys){[Environment]::SetEnvironmentVariable($name,$saved[$name])}
                Pop-Location
            }
        }
    }
    if($LayoutSteps){
        $passed=@($layoutRuns | Where-Object { !$_.ok }).Count -eq 0
        $summary=[ordered]@{ok=$passed;backend='recording';planSha256=$layoutPlan.sha;runs=$layoutRuns}
        if ($reuseLayout) { $summary.replayCache=$replayCache }
        if($PanelDir){$summary.manifestSha256=$layoutPlan.manifestSha256}
        [IO.File]::WriteAllText("$TraceDir/summary.json",($summary|ConvertTo-Json -Depth 6 -Compress))
        $summary|ConvertTo-Json -Depth 6 -Compress
        if(!$passed){throw "Layout expectations failed. See $TraceDir/summary.json"}
    }
} finally {
    if ($replayLease) { $replayLease.Dispose() }
    Close-BeRunCache $run
}
