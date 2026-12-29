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
    $state.scene=$false
    if($Gameplay -cmatch '(?m)^[ \t]*import\s+"be/live2d/Scene\.wang"\s+as\s+([a-zA-Z_]\w*)\s*;'){
        $alias=$Matches[1]
        if($Gameplay -cnotmatch ("\bavatar\s*:\s*"+$alias+"\.Scene\s*;")){return}
        $index=Get-Item -LiteralPath "$Project/live2d.scene.json" -Force
        if($index.LinkType -or $index.Length -gt 65536){throw 'Invalid scene selection'}
        $data=Get-Content -LiteralPath $index.FullName -Raw|ConvertFrom-Json -AsHashtable
        if($data.format -cne 'be.live2d-scene/1' -or $data.models -isnot [array] -or $data.models.Count -notin (1..16) -or
           @($data.models|Sort-Object -Unique).Count -ne $data.models.Count){throw 'Expected 1..16 distinct models'}
        $state.scene=$true;$state.models=$data.models
    }elseif($Gameplay -cnotmatch '(?m)^[ \t]*import\s+live2d\s*;' -or $Gameplay -cnotmatch '\bavatar\s*:\s*live2d\.Controller\s*;'){return}
    if(!$state.model){throw 'Choose a model with be package enable PROJECT live2d --model assets/NAME.model3.json'}
    return $state
}
function New-BeLive2DMobile([string]$Project,[string]$Destination) {
    $info=Get-BeLive2DSelection $Project
    if(!$info){return $false}
    $base=Split-Path (Split-Path $PSScriptRoot)
    $sdk=& "$base/tools/live2d-runtime.ps1" -Target mobile
    $wang=Get-Wang
    $storage=if(Get-BeInstalledBundle){Get-BeInstalledData}else{$base}
    $bin=Invoke-BeBuildBin -Wang $wang -Root $base -Entry "$base/src/tools/Live2DBake.wang" -OutDir "$storage/build/live2d-bake" -RequireOwnership -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 240 -SlotWaitSeconds 30
    $null=[IO.Directory]::CreateDirectory($Destination)
    [IO.File]::Copy($sdk.header,"$Destination/PurismCoreBundle.h")
    [IO.File]::Copy((Join-Path (Split-Path $sdk.header) 'LICENSE'),"$Destination/PurismCore-LICENSE.txt")
    if((Get-BeSha256File "$Destination/PurismCoreBundle.h") -cne $sdk.headerSha256 -or
       (Get-BeSha256File "$Destination/PurismCore-LICENSE.txt") -cne $sdk.licenseSha256){throw 'Live2D mobile SDK digest mismatch'}
    foreach($name in 'Live2DDraw.h','Live2DDraw.c'){[IO.File]::Copy("$PSScriptRoot/$name","$Destination/$name")}
    $models=if($info.scene){$info.models}else{$info.model}
    $definitions=[Collections.Generic.List[string]]::new()
    $writer=[IO.BinaryWriter]::new([IO.File]::Open("$Destination/live2d.belive",'CreateNew','Write','None'))
    try{
        if($info.scene){$writer.Write([Text.Encoding]::ASCII.GetBytes('BLS1'));$writer.Write([int]$info.models.Count)}
        foreach($model in $models){
            $lengthAt=$writer.BaseStream.Position
            if($info.scene){$writer.Write([int]0)}
            $definitions.Add((Write-BeLive2DModel $Project $model $base $sdk $bin $writer $info.scene))
            $end=$writer.BaseStream.Position
            if($end -gt 512MB){throw 'Live2D snapshot exceeds 512 MiB'}
            if($info.scene){
                $writer.BaseStream.Position=$lengthAt
                $writer.Write([int]($end-$lengthAt-4))
                $writer.BaseStream.Position=$end
            }
        }
    }finally{$writer.Dispose()}
    $json=if($info.scene){ConvertTo-Json -InputObject $definitions.ToArray() -Compress}else{$definitions[0]}
    if([Text.Encoding]::UTF8.GetByteCount($json) -gt 32MB){throw 'Live2D scene metadata exceeds 32 MiB'}
    [IO.File]::WriteAllText("$Destination/live2d.json",$json)
    return $true
}
function Write-BeLive2DModel($Project,$Model,$base,$sdk,$bin,$writer,$isScene){
    $run=New-BeRunCache
    try{
        $work=$run.FullName
        $null=& "$base/tools/live2d-asset.ps1" -Project $Project -Asset $Model -WebStage $work -MobileScene:$isScene
        if((Get-BeSha256File $sdk.library) -cne $sdk.librarySha256){throw 'Live2D evaluator changed'}
        Push-Location $work
        try{$report=@(Invoke-BeProcess $bin.Exe.FullName @($sdk.library,$Model) 240 -SlotWaitSeconds 30|Where-Object {$_ -clike '{*'})}
        finally{Pop-Location}
        if($report.Count -ne 1){throw 'Missing Live2D mobile bake report'}
        $layout=$report[0]|ConvertFrom-Json -AsHashtable
        if($layout.textures.Count -gt 256){throw 'Too many Live2D textures'}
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
        return [IO.File]::ReadAllText("$work/live2d.json")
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
# Use the same host edits and owned-session callbacks as the native exporter.
function Get-BeLive2DHost([string]$File,[ValidateSet('jni','vm')][string]$Kind) {
    $text=[IO.File]::ReadAllText($File).Replace("`r`n","`n")
    $hooks=Get-Content -LiteralPath "$PSScriptRoot/../native/export/LiveHooks.json" -Raw | ConvertFrom-Json -AsHashtable
    if (!$hooks[$Kind]) {throw "Missing Live2D host hooks for $Kind"}
    foreach($hook in $hooks[$Kind]){
        $text=Replace-BeLive2DHook $text $hook.find $hook.replace
    }
    return $text
}
function Add-BeLive2DFrame([string]$Entry,[bool]$Batch){
    $frame=[IO.File]::ReadAllText("$PSScriptRoot/../native/export/LiveFrame.wang.in").Replace("`r`n","`n")
    $parts=$frame.Split('// ENTRY',[StringSplitOptions]::None)
    if($parts.Count -ne 2){throw 'Invalid Live2D session template'}
    $text=Replace-BeLive2DHook ([IO.File]::ReadAllText($Entry)) 'pub fn project_frame(' 'fn live2d_game_frame('
    $text=Add-BeLive2DHook $text 'pub class NativePlayerSession { game:gameplay.Session;' $parts[0]
    $sprites=''
    if($Batch){
        $text=Add-BeLive2DHook $text 'pub fn project_sprites(session:NativePlayerSession,width:int64,height:int64)->List<float64> {' 'session.SetLiveViewport(width,height);'
        $sprites='if(session.game.avatar.viewportWidth>0){gameplay.sprites(session.game,session.game.avatar.viewportWidth,session.game.avatar.viewportHeight);}'
    }
    $text+=[char]10+(Replace-BeLive2DHook $parts[1] '// BATCH' $sprites)
    [IO.File]::WriteAllText($Entry,$text)
}
function Install-BeLive2DJni([string]$Source){
    $text=Get-BeLive2DHost $Source 'jni'
    [IO.File]::WriteAllText($Source,$text+[char]10+[IO.File]::ReadAllText("$PSScriptRoot/AndroidBridge.inc"))
}
function Install-BeLive2DAndroid([string]$Folder,[string[]]$Sources){
    $result=[Collections.Generic.List[string]]::new()
    foreach($src in $Sources){
        $name=[IO.Path]::GetFileName($src)
        if($name -notin 'PlayerActivity.java','PlayerGame.java'){$result.Add($src);continue}
        $text=[IO.File]::ReadAllText($src)
        if($name -ceq 'PlayerActivity.java'){
            $text=Add-BeLive2DHook $text 'private final class SceneFrame extends FramePipeline.Frame {' '        final ByteBuffer live=Live2DView.buffer(); int liveCount;'
            $text=Add-BeLive2DHook $text 'cpuNanos = timed ? android.os.Debug.threadCpuTimeNanos() - start : 0;' '            liveCount=game.avatar.snapshot(live);'
            $text=$text.Replace("`r`n","`n")
            $text=Replace-BeLive2DHook $text 'indirect = game.light();' 'indirect = game.avatar.indirect(game);'
            $text=Replace-BeLive2DHook $text 'angle = game.yaw(elapsed / 1_000_000L);' 'angle = (float)Math.toRadians((elapsed / 1_000_000L % 6000L)*60L/1000L);'
            $text=Add-BeLive2DHook $text 'private SceneFrame nextFrame, otherFrame;' ([IO.File]::ReadAllText("$PSScriptRoot/FrameBlend.inc"))
            $text=Add-BeLive2DHook $text 'if (frame == 0) started = now;' @'
        if(last==0 || now-last>150_000_000L || pipeline.needsSeed())resetLiveFrames();
        SceneFrame ready;
        if(liveTarget!=null && liveRemaining>0){
            liveRemaining--;
            if(liveRemaining==0){
                ready=liveTarget;rememberLive(ready);liveTarget=null;
            }else ready=interpolateLive(liveTarget,1f-(float)liveRemaining/liveSteps);
        }else{
'@
            $text=Replace-BeLive2DHook $text 'SceneFrame ready = (SceneFrame)pipeline.produce(' 'ready = (SceneFrame)pipeline.produce('
            $text=Add-BeLive2DHook $text 'otherFrame = swap;' @'
        if(activeVersion!=generation)resetLiveFrames();
        boolean smooth=probe==null && presentation==null && !PlayerConfig.PARTICLES &&
                pipeline.mode!=FramePipeline.Mode.SOLO && livePrevious!=null && ready.cpuNanos>12_000_000;
        if(smooth){
            liveTarget=ready;liveSteps=ready.cpuNanos>28_000_000 ? 3 : 2;
            liveRemaining=liveSteps-1;ready=interpolateLive(liveTarget,1f/liveSteps);
        }else rememberLive(ready);
        }
        Live2DView.submit(device,ready.live,ready.liveCount);
'@
        }else{
            $text=Add-BeLive2DHook $text 'final class PlayerGame {' '    Live2DView avatar;'
            $text=Add-BeLive2DHook $text 'byte[] archive=gameplayBytecode();' '        avatar=new Live2DView(assets);'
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
    $vm=Get-BeLive2DHost "$Player/WangGame.swift" 'vm'
    [IO.File]::WriteAllText("$Player/WangGame.swift",$vm+[char]10+[IO.File]::ReadAllText("$PSScriptRoot/AppleBridge.inc"))
    $text=[IO.File]::ReadAllText("$Player/Player.swift").Replace("`r`n","`n")
    $text=Add-BeLive2DHook $text 'private var game: GameInstance?' '    private var avatar: Live2DView?'
    $text=Add-BeLive2DHook $text 'game = try GameInstance()' '            avatar = try Live2DView(gpu,queue,library,view.colorPixelFormat,inFlightFrames)'
    $text=Add-BeLive2DHook $text 'guard BEGameFrame(game.handle, steps, mask, pose) == 1 else { return false }' '                guard avatar?.step(game.handle,steps) == true else { return false }'
    $text=Replace-BeLive2DHook $text 'uniforms[26] = indirectLight(game?.handle)' 'uniforms[26] = avatar?.indirect ?? indirectLight(game?.handle)'
    $text=Replace-BeLive2DHook $text 'uniforms[22] = BEYaw(game?.handle, Int64(elapsed * 1000))' 'uniforms[22] = Float(Int64(elapsed*1000) % 6000 * 60 / 1000) * Float.pi / 180'
    $text=Add-BeLive2DHook $text 'submitted = submission.present(command, drawable: drawable)' '        if submitted {avatar?.presented(now)}'
    $text=Replace-BeLive2DHook $text 'view.depthStencilPixelFormat = .depth32Float' 'view.depthStencilPixelFormat = .depth32Float_stencil8'
    $text=Add-BeLive2DHook $text 'desc.depthAttachmentPixelFormat = view.depthStencilPixelFormat' '        desc.stencilAttachmentPixelFormat = view.depthStencilPixelFormat'
    $text=Add-BeLive2DHook $text 'desc.depthAttachmentPixelFormat = z' '        desc.stencilAttachmentPixelFormat = z'
    $ui=Add-BeLive2DHook ([IO.File]::ReadAllText("$Player/PlayerUI.swift")) 'desc.depthAttachmentPixelFormat = depthFormat' '        desc.stencilAttachmentPixelFormat = depthFormat'
    $ui=Replace-BeLive2DHook $ui 'func encode(gameHandle: UnsafeMutableRawPointer, encoder: MTLRenderCommandEncoder, slot: Int)' '@MainActor func encode(gameHandle: UnsafeMutableRawPointer, encoder: MTLRenderCommandEncoder, slot: Int, live: Live2DView?)'
    $ui=Replace-BeLive2DHook $ui 'return BEGameTexts(gameHandle,' 'return live?.copyLabels(base,buf.count) ?? BEGameTexts(gameHandle,'
    $ui=Replace-BeLive2DHook $ui 'guard count >= 0, count <= 1024 else { return }' 'guard count > 0, count <= 1024 else { return }'
    [IO.File]::WriteAllText("$Player/PlayerUI.swift",$ui)
    [IO.File]::AppendAllText("$Player/Player.metal",[char]10+[IO.File]::ReadAllText("$PSScriptRoot/Scene.metal"))
    $text=Replace-BeLive2DHook $text '            var size = SIMD2<Float>(Float(width), Float(height))' @'
            guard let avatar else {encoder.endEncoding();return}
            let rendered=avatar.encode(encoder,slot,width,height,uniforms,Int(count)) { start, length in
            var size = SIMD2<Float>(Float(width), Float(height))
'@
    $text=Replace-BeLive2DHook $text "            encoder.setVertexBuffer(batch, offset: 0, index: 0)`n            encoder.setVertexBytes(&size," "            encoder.setVertexBuffer(batch, offset: start*32, index: 0)`n            encoder.setVertexBytes(&size,"
    $text=Replace-BeLive2DHook $text "            encoder.setFragmentTexture(hd, index: 1)`n            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: Int(count))" @'
            encoder.setFragmentTexture(hd, index: 1)
            encoder.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:6,instanceCount:length)
            }
            if !rendered {encoder.endEncoding();view.isPaused=true;NSLog("Invalid Live2D sprite scene");return}
'@
    $text=Replace-BeLive2DHook $text 'guard encodeScene(encoder, width: width, height: height) else {' 'guard encodeScene(encoder, width: width, height: height), encodeLive(encoder,slot,width,height) else {'
    $text=Replace-BeLive2DHook $text 'overlay.encode(gameHandle: game.handle, encoder: encoder, slot: slot)' 'overlay.encode(gameHandle: game.handle, encoder: encoder, slot: slot, live: avatar)'
    $text=Replace-BeLive2DHook $text 'let count = BEGameSprites(game.handle,' 'let count = avatar?.copySprites(batch.contents().assumingMemoryBound(to: Float.self)) ?? BEGameSprites(game.handle,'
    $text=Add-BeLive2DHook $text 'carry += min(delta, 250_000_000) * 60' @'
#if !BE_PARTICLES && !BE_PRESENTATION
        if delta>0, let avatar,let gamepad,behavior.table==nil {
            let old=uniforms[29],sprites = !batches.isEmpty
            let w = sprites ? Int32(overlay?.designWidth ?? Int(view.drawableSize.width)) : 0
            let h = sprites ? Int32(overlay?.designHeight ?? Int(view.drawableSize.height)) : 0
            let ok=avatar.pump(game.handle,DispatchTime.now().uptimeNanoseconds,&carry,&uniforms,w,h) {
                gamepad.batch(ticks:$0,sprites:sprites)
            }
            if ok && uniforms[29]>old {sound.play(1)}
            if ok && sprites && view.spriteStatus != Int32(uniforms[30]) {
                view.resetInput(); view.spriteStatus=Int32(uniforms[30])
            }
            return ok
        }
        avatar?.drain()
#endif
'@
    $text=Add-BeLive2DHook $text 'submission.drain()' '        avatar?.drain()'
    $text=Add-BeLive2DHook $text 'private var avatar: Live2DView?' @'
    private func encodeLive(_ encoder:MTLRenderCommandEncoder,_ slot:Int,_ w:Int,_ h:Int)->Bool{
        guard let avatar else {return false}
#if BE_PRESENTATION
        let active = presentationFrame != nil ? presentationUniforms : uniforms
#else
        let active = uniforms
#endif
        return avatar.encode(encoder,slot,w,h,active,0){_,_ in}
    }
'@
    $text=Add-BeLive2DHook $text 'submission.close()' '        avatar?.close(); avatar=nil'
    [IO.File]::WriteAllText("$Player/Player.swift",$text)
    Add-BeLive2DHook $Spec '  fileTypes:' "    belive:`n      buildPhase: resources"
}
