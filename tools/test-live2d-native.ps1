#requires -Version 7.7
# Real CC0 model, https://github.com/Speykious/arch-chan. Opt-in test only.
# Input data stays in the disposable fixture. No third-party model ships.
param([string]$SampleRoot,[switch]$FetchSample,[string]$Evidence,
      [ValidateSet('android','ios','both')][string]$Mobile,[switch]$CheckDisabled,
      [ValidateSet('2d','3d')][string]$Scene,[string]$Installed)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
if([bool]$SampleRoot -eq $FetchSample.IsPresent){throw 'Use -SampleRoot PATH_TO_LIVE2D_DIRECTORY or -FetchSample'}
$engine=Split-Path $PSScriptRoot
$be="$PSScriptRoot/be.ps1"
if($Installed){
    $Installed=(Get-Item -LiteralPath $Installed).FullName
    if(![IO.File]::Exists("$Installed/distribution.json")){throw 'Expected an installed Full engine'}
    $be="$Installed/tools/be.ps1"
}
if(($Installed -or $Scene) -and !$Mobile){throw 'Use -Mobile android, ios or both'}
$lease=New-BeRunCache
try{
    $game=$lease.FullName
    [IO.File]::WriteAllText("$game/blackengine.project.json",'{"format":"blackengine.project/1","name":"BE test"}')
    [IO.File]::WriteAllText("$game/wang.toml","[package]`nname = `"native-check`"`nversion = `"1.0.0`"`nentry = `"src/main.wang`"`n")
    $files=[ordered]@{
        'Arch Chan Model0.cdi3.json'='7ac92cf1c3d5ee0f3bc6b0dc09a0c2054e8fdcec33ad585fd76d5b12c7385f22'
        'Arch Chan Model0.physics3.json'='80c0f805f02d42830c7ea9181e17f83cd719032f5b3feccb76169f558e11280d'
        'Mouse.exp3.json'='6e5399f25f112ed3232ea3e759cdc4a00765969ffd1b8ac5e7563af5783fbc15'
        'arch chan model0.model3.json'='5c81770840211eeff4d80312a1a77a8bdb707a3ab15c14d14b1453c93082c14c'
        'Arch Chan Model0.moc3'='edd79490147c4920d16dc7c80dffe3fc998db0e599c9024c884fd9d4e1041f9b'
        'Arch Chan Model0.2048/texture_00.png'='83ada01290c90713c7b6eb7f038f513756acb7156282aeeb6e997f565dfbc246'
    }
    foreach($pair in $files.GetEnumerator()){
        $to="$game/assets/arch/$($pair.Key)"
        $null=[IO.Directory]::CreateDirectory((Split-Path $to))
        if($FetchSample){
            $url='https://raw.githubusercontent.com/Speykious/arch-chan/ed43dcf7e88d56f79d2e42fecb084bf6923f44e0/Live2D/'+$pair.Key.Replace(' ','%20')
            Invoke-WebRequest -Uri $url -OutFile $to -MaximumRetryCount 2
        }else{Copy-Item -LiteralPath (Join-Path $SampleRoot $pair.Key) -Destination $to}
        if((Get-BeSha256File $to) -cne $pair.Value){throw "Unexpected sample digest for $($pair.Key)"}
    }
    $model='assets/arch/arch chan model0.model3.json'
    if(!$Evidence){$Evidence="$engine/build/shots/live2d-$([guid]::NewGuid().ToString('N'))"}
    $folder=[IO.Directory]::CreateDirectory($Evidence).FullName
    if($Mobile){
        $project="$folder/game"
        $tools=Split-Path $be
        $template=if($Scene -eq '3d'){'demo3d'}else{'demo2d'}
        $null=& "$tools/templates.ps1" -Action Create -Project $project -Id $template -ScenePreset gameplay
        Copy-Item -LiteralPath "$game/assets/arch" -Destination "$project/assets" -Recurse
        $targets=if($Mobile -eq 'both'){'android','ios'}else{$Mobile}
        foreach($enabled in @($false,$true)){
            if(!$enabled -and !$CheckDisabled){continue}
            $label=if($enabled){'enabled'}else{'disabled'}
            if($enabled){
                $meta=Get-Content "$project/$model" -Raw | ConvertFrom-Json -AsHashtable
                $meta.FileReferences.Motions=@{Turn=@(@{File='turn.motion3.json'})}
                $meta|ConvertTo-Json -Depth 12|Set-Content "$project/assets/arch/model.model3.json"
                '{"Version":3,"Meta":{"Duration":4,"Fps":30,"Loop":true,"CurveCount":1,"TotalSegmentCount":2,"TotalPointCount":3},"Curves":[{"Target":"Parameter","Id":"ParamAngleX","Segments":[0,-25,0,2,25,0,4,-25]}]}' |
                    Set-Content "$project/assets/arch/turn.motion3.json"
                $entry="$project/src/gameplay.wang"
                $text=[IO.File]::ReadAllText($entry)
                if($Scene){
                    $text=$text.Replace('pub class Session {',"pub class Session {`n    avatar: liveScene.Scene;")
                    $spawn=@'
    const group=liveScene.New();
    const a=group.Spawn("first","assets/arch/model.model3.json",0,WORLD);
    const b=group.Spawn("second","assets/arch/arch chan model0.model3.json",0,WORLD);
    const child=group.Spawn("child","assets/arch/model.model3.json",a,WORLD);
    Assert(a==1 && b==2 && group.objects.Get(child).parent==a);
    Assert(group.Destroy(child) && group.Alive(a) && !group.Alive(child));
    const host=group.Presenter("host","assets/arch/model.model3.json",0.015,0.01,0.48);
    Assert(host==4 && group.nodes.Get(group.Index(host)).Mouth(0.6,0.4));
    Assert(group.nodes.Get(group.Index(host)).BindExpression("Mouse.exp3.json",0.8));
    group.objects.Get(a).Position(LEFT);
    group.objects.Get(b).Position(RIGHT);
    group.objects.Get(a).Scale(SIZE,SIZE,SIZE);
    group.objects.Get(b).Scale(SIZE,SIZE,SIZE);
    const first=group.nodes.Get(group.Index(a));
    const second=group.nodes.Get(group.Index(b));
    first.Order(1,-1);second.Order(2,-1);
    Assert(first.actor.Play("Turn",0) && second.actor.Set("ParamAngleX",24.0));
    Assert(second.actor.Expression("Mouse.exp3.json",1.0));
    return new Session { avatar:group,
'@
                    if($Scene -eq '3d'){
                        $spawn=$spawn.Replace('WORLD','true').Replace('LEFT','-1.2,1.12,0.0').Replace('RIGHT','1.2,0.5,0.0').Replace('SIZE','3.6')
                    }else{
                        $spawn=$spawn.Replace('WORLD','false').Replace('LEFT','0.35,0.52,0.0').Replace('RIGHT','0.65,0.52,0.0').Replace('SIZE','0.86')
                        $text=$text.Replace('    garden(p, ox, oy);','    garden(p, ox, oy);p.avatar.nodes.Get(0).Order(1,(p.batch.Len()/8) as int64);')
                        $text=$text.Replace('fn Advance(ticks: int64, keys: int64) {',@'
fn Advance(ticks: int64, keys: int64) {
        if(keys>0){
            self.avatar.objects.Get(2).Position(0.405,0.5,0.0);
            self.avatar.objects.Get(2).Scale(0.7,0.7,0.7);
            self.avatar.nodes.Get(self.avatar.Index(2)).actor.Set("ParamAngleX",-30.0);
        }
'@)
                    }
                    $text=$text.Replace('    return new Session {',$spawn)
                    $text=[regex]::Replace($text,'(?m)^    fn Advance\((?:steps|ticks): int64, keys: int64\) \{',('$0'+[char]10+@'
        const host=self.avatar.nodes.Get(self.avatar.Index(4));
        if((host.actor.elapsed/45)%2==0){
            Assert(host.PCM16("AAAA".AsBytes(),0,4,1));
        }else{Assert(host.Voice(0.0));}
'@))
                    [IO.File]::WriteAllText($entry,'import "be/live2d/Scene.wang" as liveScene;'+[char]10+$text)
                    $null=& $be live2d scene $project assets/arch/model.model3.json $model
                }else{
                $text=$text.Replace('pub class Session {',"pub class Session {`n    avatar: live2d.Controller;")
                $text=$text.Replace('    return new Session {',@'
    const a = live2d.Actor();
    Assert(a.Load("assets/arch/model.model3.json"));
    Assert(a.Place(0.7,0.5,0.9));
    Assert(a.Play("Turn",0));
    Assert(a.Expression("Mouse.exp3.json",0.25));
    return new Session { avatar: a,
'@)
                $text=$text.Replace('fn Advance(ticks: int64, keys: int64) {',@'
fn Advance(ticks: int64, keys: int64) {
        if (self.avatar.elapsed > 0 && self.avatar.elapsed < 5) {
            Assert(Math.Abs(self.avatar.Get("Hair1")) > 0.000001);
            Assert(self.avatar.Get("MouseToggle") == 0.25);
        }
        if (keys > 0) { Assert(self.avatar.Place(0.3,0.5,0.7)); }
'@)
                [IO.File]::WriteAllText($entry,"import live2d;`n"+$text)
                $null=& $be package enable $project live2d --model assets/arch/model.model3.json
                }
            }
            foreach($target in $targets){
                $dest="$folder/$label/$target"
                & "$tools/player.ps1" $target -Project $project -OutDir $dest | Out-Host
                $file=if($target -eq 'ios'){'BlackEngine-iOS.zip'}else{'blackengine-game.apk'}
                $zip=[IO.Compression.ZipFile]::OpenRead("$dest/$file")
                try{
                    foreach($item in 'live2d.json','live2d.belive','PurismCore-LICENSE.txt'){
                        $found=@($zip.Entries|Where-Object Name -ceq $item)
                        if($found.Count -ne [int]$enabled){throw "Unexpected $item in $file ($label)"}
                    }
                    if(!$enabled -and ($zip.Entries.Name -match 'Live2D|PurismCore|\.moc3$')){throw "Live2D files leaked into $file"}
                    if($Scene -and $enabled){
                        $archive=@($zip.Entries|Where-Object Name -ceq 'live2d.belive')[0]
                        $reader=[IO.BinaryReader]::new($archive.Open())
                        try{if($reader.ReadUInt32() -ne 0x31534c42 -or $reader.ReadUInt32() -ne 2){throw 'Missing second scene model'}}
                        finally{$reader.Dispose()}
                        if($target -eq 'android' -and @($zip.Entries.Name -match '^live2d\.(frag|vert)\.spv$').Count -ne 2){throw 'Vulkan pipelines missing'}
                        if($target -eq 'ios' -and $Installed -and !$zip.GetEntry('BlackEngine.xcodeproj/project.pbxproj')){throw 'Missing Xcode project'}
                        $voice=[IO.Directory]::CreateDirectory("$game/check-$target").FullName
                        $null=[IO.Directory]::CreateDirectory("$voice/src/be")
                        foreach($leaf in 'wang.toml','wang.lock','vendor'){Copy-Item -LiteralPath "$project/$leaf" -Destination $voice -Recurse}
                        Copy-Item -LiteralPath "$project/src/be/live2d" -Destination "$voice/src/be" -Recurse
                        Copy-Item "$PSScriptRoot/test-live2d-voice.wang.in" "$voice/Voice.wang"
                        $setup=@($zip.Entries|Where-Object Name -ceq 'live2d.json')[0]
                        [IO.Compression.ZipFileExtensions]::ExtractToFile($setup,"$voice/setup.json")
                        & {
                            . "$tools/wang.ps1"
                            $compiler=Get-Wang
                            Push-Location $voice
                            try{
                                Invoke-BeProcess $compiler @('check','Voice.wang','--ownership') 90 -SlotWaitSeconds 30 | Out-Host
                                Invoke-BeProcess $compiler @('run','Voice.wang') 90 -SlotWaitSeconds 30 | Out-Host
                            }finally{Pop-Location}
                        }
                    }
                }finally{$zip.Dispose()}
            }
        }
        [ordered]@{ok=$true;targets=$targets;checkedDisabled=$CheckDisabled.IsPresent;folder=$folder;
            applicationId=(Get-Content "$project/player.settings.json" -Raw|ConvertFrom-Json).applicationId}|ConvertTo-Json -Compress
        return
    }
    $null=& $be package enable $game live2d --model $model
    $hashes=[Collections.Generic.HashSet[string]]::new()
    foreach($angle in -25,0,25){
        $frame=& $be live2d render $game "$folder/angle-$angle.png" --param "ParamAngleX=$angle" --frames 3 |ConvertFrom-Json
        if(!$frame.ok -or $frame.frames -ne 3 -or $frame.triangles -ne 4786 -or $frame.drawables -ne 29 -or
           $frame.maskPasses -ne 3 -or $frame.submitted -lt 25 -or !$hashes.Add($frame.sha256)){throw "Invalid native pose $angle"}
    }
    $preview=& $be live2d preview $game --size 960x540 --frames 30 |ConvertFrom-Json
    if(!$preview.ok -or $preview.frames -ne 30){throw 'Native preview failed'}
    $null=& $be live2d export $game "$game/portable" --frames 4
    $player=@(& pwsh -NoProfile -File "$game/portable/Play.ps1")
    if($LASTEXITCODE -or !($player -match '"frames":4')){throw 'Offline viewer failed'}
    $null=& $be package disable $game live2d
    [ordered]@{ok=$true;evaluator=$preview.evaluator;backend=$preview.backend;triangles=$preview.triangles;maskPasses=$preview.maskPasses;
        distinctFrames=$hashes.Count;liveFrames=$preview.frames;exported=$true;folder=$folder}|ConvertTo-Json -Compress
}finally{Close-BeRunCache $lease}
