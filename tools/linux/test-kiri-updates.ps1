#requires -Version 7.7
# One offline Linux x64 container. No X server, GPU device or project install.
[CmdletBinding()]
param([string]$WangExe,[string]$WangLinux,[string]$Image='blackengine-kiri-linux:local')
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
if($Image -cnotmatch '\A[a-z0-9][a-z0-9./:_-]*\z'){throw 'Expected a local Kiri image reference'}
$engine=Split-Path (Split-Path $PSScriptRoot)
. "$engine/editor/tools/resolve-compiler.ps1"
. "$engine/tools/bootstrap/runtime.ps1"
$hostCompiler=if($WangExe){Resolve-PublishedEditorCompiler $WangExe}else{Resolve-PublishedEditorCompiler}
$release=Get-BeEditorRelease
$pin=$release.assets['linux-x64']
if(!$pin -or $pin.compilerSha256 -cnotmatch '\A[0-9a-f]{64}\z' -or $pin.archiveSha256 -cnotmatch '\A[0-9a-f]{64}\z'){
    throw 'Expected a reviewed Linux x64 Wang Release'
}
$docker=(Get-Command docker -CommandType Application | Select-Object -First 1).Source
$clock=[Diagnostics.Stopwatch]::StartNew()
$run=New-BeRunCache
try{
    $dir=$run.FullName
    if(!$WangLinux){
        $WangLinux=Join-Path $engine "build/wang-official-$($release.version)-linux-x64/bin/wang"
        Assert-BeRuntimePath $WangLinux
        if(![IO.Path]::Exists($WangLinux)){
            $gh=(Get-Command gh -CommandType Application | Select-Object -First 1).Source
            $null=Invoke-BeProcess $gh @('release','download',$release.tag,'--repo','neko233-com/wang-mig',
                '--pattern',$pin.archive,'--dir',$dir) 120 -SlotWaitSeconds 30
            $archive=Join-Path $dir $pin.archive
            if((Get-BeSha256File $archive) -cne $pin.archiveSha256){throw 'Unexpected Linux compiler archive'}
            & tar -xzf $archive -C $dir wang
            if($LASTEXITCODE){throw 'Cannot extract Linux Wang Release'}
            $source=Get-Item -LiteralPath "$dir/wang" -Force
            if($source.LinkType -or $source.PSIsContainer -or (Get-BeSha256File $source.FullName) -cne $pin.compilerSha256){
                throw 'Unexpected Linux compiler in the release archive'
            }
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($WangLinux))
            $temp="$WangLinux.$([guid]::NewGuid().ToString('N')).tmp"
            try{
                [IO.File]::Copy($source.FullName,$temp)
                if((Get-BeSha256File $temp) -cne $pin.compilerSha256){throw 'Linux compiler staging mismatch'}
                try{[IO.File]::Move($temp,$WangLinux)}
                catch [IO.IOException]{if(![IO.File]::Exists($WangLinux)){throw}}
            }finally{[IO.File]::Delete($temp)}
        }
    }
    $binary=Get-Item -LiteralPath $WangLinux -Force
    if($binary.PSIsContainer -or $binary.LinkType -or (Get-BeSha256File $binary.FullName) -cne $pin.compilerSha256){
        throw 'Linux compiler differs from the reviewed Wang release'
    }
    # Only immutable test inputs cross the VM boundary. All generated ELF files
    # and accepted receipts live in the disposable container's private /tmp.
    $stage=[IO.Directory]::CreateDirectory("$dir/inputs").FullName
    # Give only this child process our compiler. Parent parallel runspaces
    # share the process environment and may be building a different target.
    $cook=[Diagnostics.ProcessStartInfo]::new((Get-Process -Id $PID).Path)
    $cook.UseShellExecute=$false
    $cook.RedirectStandardOutput=$true
    $cook.RedirectStandardError=$true
    $cook.Environment['WANG_EXE']=$hostCompiler
    function Invoke-FixtureBuild([string[]]$Options){
        $cook.ArgumentList.Clear()
        foreach($arg in @('-NoProfile','-NonInteractive','-File')+$Options){$cook.ArgumentList.Add($arg)}
        $child=[Diagnostics.Process]::Start($cook)
        try{
            $stdout=$child.StandardOutput.ReadToEndAsync()
            $stderr=$child.StandardError.ReadToEndAsync()
            if(!$child.WaitForExit(180000)){$child.Kill($true);throw "Fixture build timed out in $($Options[0])"}
            if($child.ExitCode){throw "Fixture build failed in $($Options[0]) $($stderr.Result) $($stdout.Result)"}
        }finally{$child.Dispose()}
    }
    Invoke-FixtureBuild @("$engine/tools/cook-scene.ps1",'-Scene',"$engine/assets/player.scene.json",'-OutFile',"$stage/scene.bemesh")
    Invoke-FixtureBuild @("$PSScriptRoot/compile-shaders.ps1",'-OutDir',$stage,'-Presentation')
    $lesson=Join-Path $engine 'examples/cinematic-lessons/signal-pursuit'
    $scriptText=[IO.File]::ReadAllText("$lesson/main.director.json")
    $track=[IO.File]::ReadAllText("$lesson/main.cinematic.json")
    $signer=[Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
    try{
        [IO.File]::WriteAllBytes("$stage/publisher.der",$signer.ExportSubjectPublicKeyInfo())
        function Write-SignedFixture([string]$Name,[int]$Version,[int]$Brightness){
            $post=[ordered]@{format='be.post/1';enabled=$true;brightness=$Brightness;contrast=256;saturation=220
                vignette_strength=30;vignette_radius=140;bloom_threshold=180;bloom_strength=35;tonemap=$false}|ConvertTo-Json -Compress
            $parts=foreach($text in $track,$scriptText,$post){
                $bytes=[Text.Encoding]::UTF8.GetBytes($text)
                '{0}:{1}' -f $bytes.Length,[Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($bytes))
            }
            $body="BEPRES1:main:${Version}:"+($parts -join ':')
            $signature=$signer.SignData([Text.Encoding]::ASCII.GetBytes("BEP1:com.blackengine.kiri:$body"),
                [Security.Cryptography.HashAlgorithmName]::SHA256,[Security.Cryptography.DSASignatureFormat]::IeeeP1363FixedFieldConcatenation)
            $record=[ordered]@{head=$body+':'+[Convert]::ToBase64String($signature);timeline=$track;director=$scriptText;post=$post}
            [IO.File]::WriteAllText("$stage/$Name.json",($record|ConvertTo-Json -Compress))
        }
        Write-SignedFixture 'first' 1 8
        Write-SignedFixture 'invalid' 2 1000
        Write-SignedFixture 'next' 3 24
    }finally{$signer.Dispose()}
    $probe=@'
import fs;
import os;
import "src/platform/PlayerFeedHttp.wang" as http;
import "src/platform/SignedPlayerCode.wang" as code;
import "src/runtime/PlayerPresentation.wang" as feeds;
import "src/runtime/PresentationClock.wang" as clock;
import "src/graphics/VulkanPlayerScene.wang" as model;
import "src/graphics/VulkanX11Mesh.wang" as mesh;
import "src/graphics/Swapchain.wang" as wsi;
@Version("1")

fn main(){
    AssertEq(os.platform(),"linux");
    const rejected=wsi.WsiProbeX11(Ptr.Null(),0,1920,1080);
    Assert(!rejected.ok);
    AssertEq(rejected.error,"wsi: X11 Vulkan surface requires a Display, Window and positive pixel extent");
    for path in ["mesh.vert.spv","mesh.frag.spv","post.vert.spv","post.frag.spv"]{
        Assert(mesh.ValidShader(fs.read_byte_buf(path)));
    }
    const scene=model.Read(fs.read_byte_buf("scene.bemesh"),false);
    if(!scene.ok){Panic(scene.error);}
    scene.Extent(1920,1080);
    scene.packet.Build(0);
    Assert(scene.ProjectPrepared(0));
    const original=scene.vertex.x;
    const store=os.cwd()+"/state";
    const spki=os.cwd()+"/publisher.der";
    Assert(http.PrivateDirectory(store));
    const owner=feeds.Open("https://example.invalid/test",store,spki,"com.blackengine.kiri","main");
    if(owner.status!=""){Panic(owner.status);}
    // Inject complete snapshots at the normal fetch-worker handoff. Keep
    // polling disabled while testing the tick owner's real signed commits.
    owner.nextPoll=60000;
    const first=fs.read_text("first.json");
    Assert(owner.output.TrySend(first));
    Assert(owner.Poll(0));
    AssertEq(owner.floor,1);
    const current=owner.receiver.runtime.generations.Get(owner.receiver.runtime.activeSlot);
    AssertEq(current.post.params.brightness,8);
    const facts:Map<string,int64> = Map.New();
    for i in 0..3{Assert(current.movie.Step(1000,facts));}
    Assert(current.movie.session.waiting);
    Assert(current.movie.Post("intercept"));
    Assert(owner.output.TrySend(fs.read_text("invalid.json")));
    Assert(!owner.Poll(1));
    AssertEq(owner.floor,1);
    const next=fs.read_text("next.json");
    Assert(owner.output.TrySend(next.Replace("BEPRES1:main:3:","BEPRES1:main:4:")));
    Assert(!owner.Poll(2));
    AssertEq(owner.floor,1);
    Assert(owner.output.TrySend(next));
    Assert(owner.Poll(3));
    AssertEq(owner.floor,3);
    const live=owner.receiver.runtime.generations.Get(owner.receiver.runtime.activeSlot);
    AssertEq(live.post.params.brightness,24);
    AssertEq(live.movie.session.timeMs,3000);
    Assert(live.movie.session.waiting);
    facts.Set("target_visible",1);
    Assert(live.movie.Step(20,facts));
    AssertEq(live.movie.session.beatId,"intercept");
    const frame=live.movie.SampleCamera("en");
    Assert(scene.UseCamera(frame));
    Assert(scene.ProjectPrepared(0));
    Assert(scene.vertex.x!=original);
    Assert(owner.output.TrySend(first));
    Assert(!owner.Poll(4));
    AssertEq(owner.floor,3);
    owner.Close();
    const restored=feeds.Open("https://example.invalid/test",store,spki,"com.blackengine.kiri","main");
    AssertEq(restored.floor,3);
    restored.Close();
    const bad=code.Parse(Json.Parse(r#"{"format":"be.signed-code-player/1","url":"https://example.invalid/script"}"#));
    Assert(!bad.enabled && bad.error!="");
    const paced=clock.New(60,0);
    Assert(paced.Ready(0));
    paced.Presented(0);
    Assert(!paced.Ready(16) && paced.Ready(17));
    Io.Println("LINUX_KIRI_UPDATES_OK v1-v3 waiting=3000 intercept recovered=3");
}
'@
    [IO.File]::WriteAllText("$stage/main.wang",$probe)
    # Materialize the actual import closure instead of sharing the checkout.
    $pending=[Collections.Generic.Stack[string]]::new()
    $pending.Push('main.wang')
    $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    while($pending.Count){
        $path=$pending.Pop()
        if(!$seen.Add($path)){continue}
        $source=if($path -ceq 'main.wang'){"$stage/main.wang"}else{Join-Path $engine $path}
        if($path -cne 'main.wang'){
            $item=Get-Item -LiteralPath $source -Force
            if($item.LinkType -or $item.PSIsContainer){throw "Invalid Kiri source $path"}
            $dest=Join-Path $stage $path
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))
            [IO.File]::Copy($source,$dest)
        }
        foreach($match in [regex]::Matches([IO.File]::ReadAllText($source),'(?m)^\s*import\s+"([^"]+\.wang)"')){
            $entry=[IO.Path]::GetFullPath($match.Groups[1].Value,[IO.Path]::GetDirectoryName((Join-Path $engine $path)))
            $relative=[IO.Path]::GetRelativePath($engine,$entry).Replace('\','/')
            if(!$relative.StartsWith('src/',[StringComparison]::Ordinal)){throw "Unexpected Kiri import $relative"}
            $pending.Push($relative)
        }
    }
    $inside=@'
$ErrorActionPreference='Stop'
$arch=(& uname -sm | Out-String).Trim()
if($arch -cne 'Linux x86_64'){throw "Unexpected Kiri target $arch"}
if((Get-FileHash /opt/wang).Hash.ToLowerInvariant() -cne $env:BE_COMPILER_SHA){throw 'Linux compiler changed after staging'}
Copy-Item -LiteralPath /inputs -Destination /tmp/verify -Recurse
Set-Location -LiteralPath /tmp/verify
$env:TARGET_CC='/usr/bin/cc'
& /opt/wang build-bin main.wang --target x86_64-unknown-linux-gnu --backend native --no-plugins -o bin
if($LASTEXITCODE){throw 'Linux native build failed'}
$executables=@(Get-ChildItem bin -File | Where-Object {($_.UnixFileMode -band [IO.UnixFileMode]::UserExecute) -and $_.Extension -eq ''})
if($executables.Count -ne 1){throw 'Expected one native Linux executable'}
$header=[byte[]]::new(20)
$file=$executables[0].OpenRead()
try{$file.ReadExactly($header)}finally{$file.Dispose()}
if([BitConverter]::ToUInt32($header,0) -ne 0x464c457f -or $header[4] -ne 2 -or [BitConverter]::ToUInt16($header,18) -ne 62){
    throw 'Expected ELF64 for x86_64'
}
& $executables[0].FullName
if($LASTEXITCODE){throw 'Signed presentation transaction failed'}
'@
    [IO.File]::WriteAllText("$stage/run.ps1",$inside)
    $argsForDocker=@('--context','kiri','run','--rm','--pull','never','--network','none','--platform','linux/amd64',
        '--mount',"type=bind,source=$stage,target=/inputs,readonly",
        '--mount',"type=bind,source=$($binary.FullName),target=/opt/wang,readonly",
        '-e',"BE_COMPILER_SHA=$($pin.compilerSha256)",$Image,'pwsh','-NoProfile','-NonInteractive','-File','/inputs/run.ps1')
    $diagnostics=[Collections.Generic.List[string]]::new()
    try{Invoke-BeProcess $docker $argsForDocker 240 -SlotWaitSeconds 30 | ForEach-Object {$diagnostics.Add($_)}}
    catch{throw "Kiri Linux hot-update probe failed. $_`n$(($diagnostics|Select-Object -Last 12) -join "`n")"}
    if($diagnostics -cnotcontains 'LINUX_KIRI_UPDATES_OK v1-v3 waiting=3000 intercept recovered=3'){
        throw "Missing Kiri Linux runtime evidence: $($diagnostics -join ' ')"
    }
    [ordered]@{ok=$true;target='linux-x64';runner='kiri';image=$Image;wang=$release.version;compilerSha256=$pin.compilerSha256
        backend='vulkan';headless=$true;gpu=$false;network=$false;spirv=4;accepted=@(1,3);restored=3
        retainedMs=3000;branch='intercept';rejected=@('bad-signature','invalid-post','rollback')
        signedCode='invalid-profile-rejected';elapsedMs=$clock.ElapsedMilliseconds}|ConvertTo-Json -Compress
}finally{
    Close-BeRunCache $run
}
