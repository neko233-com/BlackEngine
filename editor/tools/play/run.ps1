#requires -Version 7.7
param([Parameter(Mandatory)][string]$Project,
      [Parameter(Mandatory)][ValidatePattern('\A[a-f0-9]{24}\z')][string]$Session,
      [ValidateSet('Editor','Gameplay')][string]$GizmoEntry)
$ErrorActionPreference='Stop'
$engine=[IO.Path]::GetFullPath("$PSScriptRoot/../../..")
. "$engine/scripts/guard.ps1"
$wang=Get-Wang
$SceneGizmos=[bool]$GizmoEntry
$run=New-BeRunCache
try {
    $stage=$run.FullName

    $src=[IO.Directory]::CreateDirectory("$stage/src").FullName
    Copy-Item -LiteralPath "$engine/wang.toml" -Destination $stage
    Copy-Item -LiteralPath "$engine/editor/src/PlayWire.wang" -Destination $src
    $entry="$src/PlayerGeometry.wang"
    [IO.File]::WriteAllText($entry,'@Version("1")')
    $strokes=@'
    var visible:int64=0;
    for i in 0..batch.count{if(batch.VisibleAt(i as int32)){visible+=1;}}
    stream.Put(visible);
    for i in 0..batch.count{
        if(!batch.VisibleAt(i as int32)){continue;}
        const e=batch.lines.Get(i as int32);
        stream.Real(e.x);stream.Real(e.y);stream.Real(e.z);
        stream.Real(e.u);stream.Real(e.v);stream.Real(e.w);
        stream.Put(e.rgb);if(e.skill){stream.Put(1);}else if(e.label!=""){if(e.screen){stream.Put(3);}else{stream.Put(2);}stream.Text(e.label);}else{stream.Put(0);}
    }
'@
    if($SceneGizmos){
        $hooks=@{}
        $file="$Project/Editor/Gizmos.wang"
        if($GizmoEntry -ceq 'Editor'){
            foreach($path in "$Project/Editor",$file){
                $item=Get-Item -LiteralPath $path -Force
                if($item.LinkType -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Linked Scene preview source'}
            }
            $leaf='gameplay.wang'
            [void][IO.Directory]::CreateDirectory("$src/project")
            [IO.File]::Copy($file,"$src/project/$leaf")
            & "$engine/tools/stage-visuals.ps1" -Stage $stage -Development -Compiler $wang -SceneHooks $hooks
        }else{
            $manifest=Get-Content -LiteralPath "$Project/blackengine.project.json" -Raw | ConvertFrom-Json
            $leaf=Split-Path -Leaf $manifest.gameplay
            & "$engine/tools/stage-game.ps1" -Project $Project -Stage $stage -ModuleSourcesOnly -Development -Compiler $wang -SceneHooks $hooks
        }
        if(!$hooks.Count){throw 'Define pub fn OnDrawGizmos(g:Gizmos.Context) or OnDrawGizmosSelected in Editor/Gizmos.wang or gameplay.wang'}
        $module="$src/project/core/Debug.wang"
        $context=[IO.File]::ReadAllText("$PSScriptRoot/GizmoContext.wang.in")
        $debug=[IO.File]::ReadAllText($module)
        [IO.File]::WriteAllText($module,'import "../../PlayWire.wang" as wire;'+[Environment]::NewLine+$debug+[Environment]::NewLine+$context)
        $always=if($hooks.ContainsKey('OnDrawGizmos')){'hooks.OnDrawGizmos(g);'}else{''}
        $selected=if($hooks.ContainsKey('OnDrawGizmosSelected')){'hooks.OnDrawGizmosSelected(g);'}else{''}
        $adapter=[IO.File]::ReadAllText("$PSScriptRoot/Gizmos.wang.in").Replace('@ENTRY@',$leaf).Replace(
            '@ALWAYS@',$always).Replace('@SELECTED@',$selected).Replace('@STROKES@',$strokes)
    }else{
    $settings=Get-Content -LiteralPath "$Project/game.settings.json" -Raw | ConvertFrom-Json
    & "$engine/tools/stage-game.ps1" -Project $Project -Stage $stage -Entry $entry -Speed $settings.speed -GameplayOnly -Development
    # Frame API 2 retains poses on the session. Legacy frame returns them.
    # Select once at compile time, never branch or parse source on a tick.
    $adapter=[IO.File]::ReadAllText($entry)
    $manifest=Get-Content -LiteralPath "$Project/blackengine.project.json" -Raw | ConvertFrom-Json
    $gameplay=[IO.File]::ReadAllText("$src/project/$(Split-Path -Leaf $manifest.gameplay)")
    $capture='stream.Put(0);stream.Put(0);'
    $advance=''
    $lines=''
    if($gameplay -cmatch '(?m)^\s*import\s+"core/Debug\.wang"\s+as\s+(\w+)\s*;' -and
       $gameplay -cmatch ('\bdebug\s*:\s*'+$Matches[1]+'\.Batch\s*;')){
        foreach($leaf in 'core/Debug.wang','game/SkillIndicator.wang'){
            if(![IO.File]::Exists("$src/project/$leaf")){
                [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName("$src/project/$leaf"))
                Copy-Item -LiteralPath "$engine/src/$leaf" -Destination "$src/project/$leaf"
            }
        }
        $advance='session.debug.BeginFrame(ticks);'
        $lines="    const batch=session.debug;`n"+$strokes
    }
    if($gameplay -cmatch '(?m)^\s*import\s+"GameObject\.wang"\s+as\s+(\w+)\s*;' -and
       $gameplay -cmatch ('\bobjects\s*:\s*'+$Matches[1]+'\.World\s*;')){
        # Earlier projects can use the built-in modules in a Play stage
        # without changing the checkout. Project copies take precedence.
        foreach($leaf in 'GameObject.wang','Component.wang'){
            if(![IO.File]::Exists("$src/project/$leaf")){
                Copy-Item -LiteralPath "$engine/src/core/$leaf" -Destination "$src/project/$leaf"
            }
        }
        Copy-Item -LiteralPath "$PSScriptRoot/Objects.wang" -Destination $src
        $adapter='import "Objects.wang" as objects;'+[Environment]::NewLine+$adapter
        $capture='objects.Capture(session.objects,stream);'
        $advance+='if(port.ControlId()>0 && session.objects.Alive(port.ControlId())){session.objects.Get(port.ControlId()).SetValue(port.ControlValue());}'
    }
    $sample=if($adapter.Contains('pub fn project_frame_api(')){
        'project_frame(session,ticks,keys);const frame=session.poses;'
    }else{'const frame=project_frame(session,ticks,keys);'}
    $adapter='import "PlayWire.wang" as wire;'+[Environment]::NewLine+$adapter+@"

pub fn play_sample(session:gameplay.Session,ticks:int64,keys:int64,port:wire.Port,stream:wire.Stream){
    $advance
    $sample
    if(frame.Len()!=68){Panic("Invalid gameplay frame length");}
    for i in 0..68{port.Write(i as int32,frame.Get(i as int32));}
    $capture
    $lines
}
"@
    }
    [IO.File]::WriteAllText($entry,$adapter)
    Copy-Item -LiteralPath "$PSScriptRoot/Worker.wang" -Destination "$src/main.wang"
    Push-Location $stage
    try {
        $build=Invoke-BeBuildBin -Wang $wang -Root $stage -Entry 'src/main.wang' -OutDir "$stage/bin" -NoCache -SlotWaitSeconds 15 -TimeoutSeconds 120 -ExtraArgs @('--backend','native','--no-plugins')
        $arguments=@($Session)
        if($SceneGizmos){$arguments+='scene'}
        & $build.Exe.FullName @arguments 1>$null
        if($LASTEXITCODE){throw "Play worker stopped ($LASTEXITCODE)"}
    } finally { Pop-Location }
} finally { Close-BeRunCache $run }
