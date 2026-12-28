#requires -Version 7.7
# Mobile hosts only see the selected snapshot. Never load native code from
# the game project. Compile the verified C99 evaluator for each target ABI.
function Get-BeLive2DSelection([string]$Project,[string]$Gameplay=''){
    if(!$Project -or ![IO.File]::Exists("$Project/vendor/BlackEngine-Live2D/be-live2d.json")){return}
    $state=& "$PSScriptRoot/../live2d-package.ps1" -Action resolve -Project $Project
    if(!$state.enabled){return}
    if(!$Gameplay){
        $meta=Get-Content -LiteralPath "$Project/blackengine.project.json" -Raw|ConvertFrom-Json -AsHashtable
        if($meta.gameplay -cnotin 'src/gameplay.wang','src/GamePlay.wang'){throw 'Unsupported game entry'}
        $file=Get-Item -LiteralPath (Join-Path $Project $meta.gameplay) -Force
        if($file.LinkType -or $file.Length -gt 4MB){throw 'Unexpected Live2D game entry'}
        $Gameplay=[IO.File]::ReadAllText($file.FullName)
    }
    if($Gameplay -cnotmatch '(?m)^[ \t]*import\s+live2d\s*;' -or $Gameplay -cnotmatch '\bavatar\s*:\s*live2d\.Controller\s*;'){return}
    if(!$state.model){throw 'Choose a model with be package enable PROJECT live2d --model assets/NAME.model3.json'}
    return $state
}
function New-BeLive2DMobile([string]$Project,[string]$Destination) {
    $info=Get-BeLive2DSelection $Project
    if(!$info){return $false}
    $base=Split-Path (Split-Path $PSScriptRoot)
    $sdk=& "$base/tools/live2d-runtime.ps1" -Target mobile
    $wang=Get-Wang
    $run=New-BeRunCache
    try{
        $work=$run.FullName
        $null=& "$base/tools/live2d-asset.ps1" -Project $Project -Asset $info.model -WebStage $work
        $storage=if(Get-BeInstalledBundle){Get-BeInstalledData}else{$base}
        $bin=Invoke-BeBuildBin -Wang $wang -Root $base -Entry "$base/src/tools/Live2DBake.wang" -OutDir "$storage/build/live2d-bake" -RequireOwnership -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 240 -SlotWaitSeconds 30
        if((Get-BeSha256File $sdk.library) -cne $sdk.librarySha256){throw 'Live2D evaluator changed'}
        Push-Location $work
        try{$report=@(Invoke-BeProcess $bin.Exe.FullName @($sdk.library,$info.model) 240 -SlotWaitSeconds 30|Where-Object {$_ -clike '{*'})}
        finally{Pop-Location}
        if($report.Count -ne 1){throw 'Missing Live2D mobile bake report'}
        $layout=$report[0]|ConvertFrom-Json -AsHashtable
        $null=[IO.Directory]::CreateDirectory($Destination)
        [IO.File]::Copy($sdk.header,"$Destination/PurismCoreBundle.h")
        [IO.File]::Copy((Join-Path (Split-Path $sdk.header) 'LICENSE'),"$Destination/PurismCore-LICENSE.txt")
        if((Get-BeSha256File "$Destination/PurismCoreBundle.h") -cne $sdk.headerSha256 -or
           (Get-BeSha256File "$Destination/PurismCore-LICENSE.txt") -cne $sdk.licenseSha256){throw 'Live2D mobile SDK digest mismatch'}
        foreach($name in 'Live2DDraw.h','Live2DDraw.c'){[IO.File]::Copy("$PSScriptRoot/$name","$Destination/$name")}
        [IO.File]::Copy("$work/live2d.json","$Destination/live2d.json")
        $writer=[IO.BinaryWriter]::new([IO.File]::Open("$Destination/live2d.belive",'CreateNew','Write','None'))
        try{
            $writer.Write([Text.Encoding]::ASCII.GetBytes('BLD1'))
            $writer.Write([int]$layout.textures.Count)
            $writer.Write([int]([IO.FileInfo]"$work/moc.raw").Length)
            $writer.Write([int]$layout.width)
            $moc=[IO.File]::OpenRead("$work/moc.raw")
            try{$moc.CopyTo($writer.BaseStream)}finally{$moc.Dispose()}
            for($i=0;$i -lt $layout.textures.Count;$i++){
                $image=$layout.textures[$i]
                $writer.Write([int]$image.w);$writer.Write([int]$image.h)
                $src=[IO.File]::OpenRead("$work/tex$i.rgba")
                try{
                    if($src.Length -ne $image.w*$image.h*4){throw 'Invalid Live2D texture'}
                    $src.CopyTo($writer.BaseStream)
                }finally{$src.Dispose()}
            }
        }finally{$writer.Dispose()}
        return $true
    }finally{Close-BeRunCache $run}
}
function Add-BeLive2DHook([string]$Text,[string]$Anchor,[string]$Patch) {
    if($Text.Split($Anchor,[StringSplitOptions]::None).Length -ne 2){throw "Live2D host contract changed: $Anchor"}
    return $Text.Replace($Anchor,$Anchor+[char]10+$Patch)
}
function Replace-BeLive2DHook([string]$Text,[string]$Anchor,[string]$Patch) {
    if($Text.Split($Anchor,[StringSplitOptions]::None).Length -ne 2){throw "Live2D host contract changed: $Anchor"}
    $Text.Replace($Anchor,$Patch)
}
function Add-BeLive2DFrame([string]$Entry,[bool]$Batch){
    # Wang Embed verifies the WBC unit at each export call. Evaluate the model
    # and reusable sprite batch inside the existing game tick after first bind.
    $text=Replace-BeLive2DHook ([IO.File]::ReadAllText($Entry)) 'pub fn project_frame(' 'fn live2d_game_frame('
    $sprites=''
    if($Batch){
        $text=Add-BeLive2DHook $text 'pub fn project_sprites(session:gameplay.Session,width:int64,height:int64)->List<float64> {' 'session.avatar.viewportWidth=width;session.avatar.viewportHeight=height;'
        $sprites='if(session.avatar.viewportWidth>0){gameplay.sprites(session,session.avatar.viewportWidth,session.avatar.viewportHeight);}'
    }
    $text+=@"

pub fn project_frame(session:gameplay.Session,ticks:int64,keys:int64)->List<float64> {
    let poses=live2d_game_frame(session,ticks,keys);
    if(session.avatar.path!=""){session.avatar.Frame("",ticks);}
    $sprites
    return poses;
}
pub fn project_live2d(session:gameplay.Session,setup:string,ticks:int64)->List<float64> {
    session.avatar.Frame(setup,ticks);return session.avatar.packet;
}

"@
    [IO.File]::WriteAllText($Entry,$text)
}
function Install-BeLive2DJni([string]$Source){
    $text=[IO.File]::ReadAllText($Source)
    $text=Add-BeLive2DHook $text 'struct BeGame {' '    int64_t liveWidth=0,liveHeight=0;'
    $text=Replace-BeLive2DHook $text 'static bool ReadArray(WangEngine* engine,float* output,size_t capacity,size_t* count) {' 'static bool ReadArray(WangEngine* engine,float* output,size_t capacity,size_t* count,uint64_t retained=0) {'
    $text=Replace-BeLive2DHook $text 'const uint64_t handle=wang_embed_result_handle(engine);' 'const uint64_t handle=retained?retained:wang_embed_result_handle(engine);'
    $text=Replace-BeLive2DHook $text 'if(Call(game->engine,nullptr,"project_sprites",args,3,&result)!=WANG_OK || !ReadArray(game->engine,data,8192,&count) ||' @'
uint64_t batch=0;
    if(game->frameApi==2 && width==game->liveWidth && height==game->liveHeight){
        if(wang_embed_value_retain_key(game->engine,game->session,"batch",5,&batch)!=WANG_OK || !batch)return -1;
    }else{
        if(Call(game->engine,nullptr,"project_sprites",args,3,&result)!=WANG_OK)return -1;
        game->liveWidth=width;game->liveHeight=height;
    }
    if(!ReadArray(game->engine,data,8192,&count,batch) ||
'@
    [IO.File]::WriteAllText($Source,$text+[char]10+[IO.File]::ReadAllText("$PSScriptRoot/AndroidBridge.inc"))
}
function Install-BeLive2DAndroid([string]$Folder,[string[]]$Sources){
    $result=[Collections.Generic.List[string]]::new()
    foreach($src in $Sources){
        $name=[IO.Path]::GetFileName($src)
        if($name -notin 'PlayerActivity.java','PlayerGame.java'){$result.Add($src);continue}
        $text=[IO.File]::ReadAllText($src)
        if($name -ceq 'PlayerActivity.java'){
            $text=Add-BeLive2DHook $text 'layout.addView(view);' '            game.avatar=new Live2DView(this); layout.addView(game.avatar);'
            $text=Add-BeLive2DHook $text 'super.onResume();' '        if(game!=null && game.avatar!=null)game.avatar.onResume();'
            $text=Add-BeLive2DHook $text 'rhi.pause();' '        if(game!=null && game.avatar!=null)game.avatar.onPause();'
        }else{
            $text=Add-BeLive2DHook $text 'final class PlayerGame {' '    Live2DView avatar;'
            $text=Add-BeLive2DHook $text 'byte[] archive=gameplayBytecode();' '        if(avatar!=null)avatar.resetSession();'
            $text=Add-BeLive2DHook $text 'sample(handle,count,keys,poses);' '        if(avatar!=null)avatar.step(handle,count);'
        }
        [IO.File]::WriteAllText("$Folder/$name",$text)
        $result.Add("$Folder/$name")
    }
    $result.Add("$PSScriptRoot/Live2DView.java")
    $result.ToArray()
}
function Install-BeLive2DIos([string]$Player,[string]$Spec){
    [IO.File]::Copy("$PSScriptRoot/Live2DView.swift","$Player/Live2DView.swift")
    [IO.File]::AppendAllText("$Player/Bridge.h","`n#include `"Live2DDraw.h`"`n")
    $vm=[IO.File]::ReadAllText("$Player/WangGame.swift").Replace("`r`n","`n")
    $vm=Add-BeLive2DHook $vm 'private final class WangGameState {' '    var liveWidth:Int64 = 0, liveHeight:Int64 = 0, liveBatch = false'
    $vm=Add-BeLive2DHook $vm 'session = wang_embed_result_handle(e)' '        liveBatch = api.i == 2'
    $vm=Replace-BeLive2DHook $vm @'
        guard call("", "project_sprites", [s, wv, hv]) != nil else { return -1 }
        let h = wang_embed_result_handle(e)
'@ @'
        var h:UInt64=0
        if liveBatch && w==liveWidth && hgt==liveHeight {
            guard wang_embed_value_retain_key(e,session,"batch",5,&h)==Int32(WANG_OK.rawValue) else {return -1}
        }else{
            guard call("", "project_sprites", [s, wv, hv]) != nil else { return -1 }
            h=wang_embed_result_handle(e)
            liveWidth=w;liveHeight=hgt
        }
'@
    [IO.File]::WriteAllText("$Player/WangGame.swift",$vm+[char]10+[IO.File]::ReadAllText("$PSScriptRoot/AppleBridge.inc"))
    $text=[IO.File]::ReadAllText("$Player/Player.swift")
    $text=Add-BeLive2DHook $text 'private var game: GameInstance?' '    private var avatar: Live2DView?'
    $text=Add-BeLive2DHook $text 'game = try GameInstance()' '            avatar = try Live2DView(parent: view)'
    $text=Add-BeLive2DHook $text 'guard BEGameFrame(game.handle, steps, mask, pose) == 1 else { return false }' '                guard avatar?.step(game.handle,steps) == true else { return false }'
    $text=Add-BeLive2DHook $text 'submitted = submission.present(command, drawable: drawable)' '        if submitted { avatar?.display() }'
    $text=Add-BeLive2DHook $text 'submission.close()' '        avatar?.close(); avatar=nil'
    [IO.File]::WriteAllText("$Player/Player.swift",$text)
    $Spec=Add-BeLive2DHook $Spec '  fileTypes:' "    belive:`n      buildPhase: resources"
    Add-BeLive2DHook $Spec '      - sdk: GameController.framework' "      - sdk: GLKit.framework`n      - sdk: OpenGLES.framework"
}
