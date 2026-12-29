#requires -Version 7.7
# Pure-Wang host ABI smoke for the Android-tag particle WBC (no device install).
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Project,[ValidateRange(1,4)][int]$Speed=1,
    [string]$Root=(Split-Path -Parent (Split-Path -Parent $PSScriptRoot)))
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$Root=[IO.Path]::GetFullPath($Root)
$Project=(Get-Item -LiteralPath $Project -Force).FullName
. (Join-Path $Root 'scripts/guard.ps1')
. (Join-Path $Root 'tools/wang.ps1')
$wang=Get-Wang
$wangRepo=Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $wang))
$embed=& "$PSScriptRoot/build-embed.ps1" -Action status -Root $Root|ConvertFrom-Json -AsHashtable -DateKind String
if(!$embed.verified -or $embed.wangReleaseTag -notmatch '^v\d+\.\d+\.\d+$'){
    throw 'Exact-tag Android Embed libraries are not verified'
}
if(!$IsMacOS -or [Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString() -cne 'Arm64'){
    throw '[blocked] This pure-Wang host probe currently uses the exact-tag Apple Silicon Embed dylib'
}
$releaseVersion=$embed.wangReleaseTag.Substring(1)
$hostEmbed=Join-Path $wangRepo "target/be-embed-release-$releaseVersion/aarch64-apple-darwin/release/libwang_embed.dylib"
if(!(Test-Path -LiteralPath $hostEmbed -PathType Leaf)){throw "Exact-tag host Embed dylib is missing: $hostEmbed"}
$hostEmbedHash=(Get-FileHash -LiteralPath $hostEmbed -Algorithm SHA256).Hash.ToLowerInvariant()

$info=Get-Content -LiteralPath (Join-Path $Project 'blackengine.project.json') -Raw|ConvertFrom-Json -AsHashtable -DateKind String
if($info.template -cne 'demo2d'){throw 'Particle WBC host probe requires a Demo2D project'}
$run=Join-Path $Root "build/android-particle-wbc-abi/$([guid]::NewGuid().ToString('N'))"
[void][IO.Directory]::CreateDirectory($run)
$projectCopy=Join-Path $run 'project'
Copy-Item -LiteralPath $Project -Destination $projectCopy -Recurse
$particlePath=Join-Path $projectCopy 'assets/particles.json'
[ordered]@{format='blackengine.particles/1';enabled=$true;canvas=$true;seed=233;count=48;life=48;interval=24;x=0;y=1000;z=0;rgb='FFB84D'}|
    ConvertTo-Json -Compress|Set-Content -LiteralPath $particlePath -Encoding utf8NoBOM

$stage=Join-Path $run 'player-stage'
[void][IO.Directory]::CreateDirectory((Join-Path $stage 'src'))
Copy-Item -LiteralPath (Join-Path $Root 'src/PlayerGeometry.wang') -Destination (Join-Path $stage 'src/PlayerGeometry.wang')
$modules=Join-Path $run 'modules'
$receipt=& (Join-Path $Root 'tools/build-wanglib.ps1') -Source $projectCopy -Action Build -Out $modules -Platform android `
    -PlayerEntry (Join-Path $stage 'src/PlayerGeometry.wang') -Speed $Speed|ConvertFrom-Json -AsHashtable -DateKind String
if(!$receipt.wbcComplete -or $receipt.platform -cne 'android' -or $receipt.target -cne 'android' -or
   $receipt.entry -cne 'src/BeGameModules_android.wang'){
    throw 'Particle WBC module build did not produce the verified Android entry root'
}
$inventory=Get-Content -LiteralPath (Join-Path $modules 'modules.json') -Raw|ConvertFrom-Json -AsHashtable -DateKind String
$requiredModules=@('src/BeGameModules_android.wang','src/BePlayerVfx.wang','src/particles/PlayerEmitter.wang','packages/vfx/src/Vfx.wang')
foreach($module in $requiredModules){if($module -cnotin $inventory.compiled){throw "Particle WBC inventory is missing $module"}}
$pack=Get-Content -LiteralPath (Join-Path $modules 'gameplay.pack.json') -Raw|ConvertFrom-Json -AsHashtable -DateKind String
if($pack.target -cne 'wanglib-android' -or !$pack.execution.wbc_complete){throw 'Particle WBC pack is not a complete Android WBC image'}
$wbc=Join-Path $run 'gameplay.wanglib'
Copy-Item -LiteralPath (Join-Path $modules 'gameplay.wanglib') -Destination $wbc
$wbcBytes=(Get-Item -LiteralPath $wbc).Length
$wbcHash=(Get-FileHash -LiteralPath $wbc -Algorithm SHA256).Hash.ToLowerInvariant()

$probe=@'
import os;
@Version("1")

fn Call(lib:string,engine:ptr,module:string,name:string,input:ptr,argc:int64,output:ptr) {
    var m=Ptr.Null();
    if (module!="") { m=Ptr.ToCstr(module); }
    const n=Ptr.ToCstr(name);
    const code=Ptr.CallI32(Ptr.Resolve(lib,"wang_embed_call"),engine,m,module.Len(),n,name.Len(),input,argc,output);
    if (module!="") { Ptr.Free(m); }
    Ptr.Free(n);
    if (code!=0) { Panic(module+"::"+name+" returned "+ToString(code)); }
}
fn Handle(lib:string,engine:ptr)->int64 { return Ptr.CallI64(Ptr.Resolve(lib,"wang_embed_result_handle"),engine); }
fn Release(lib:string,engine:ptr,handle:int64) {
    if (handle!=0) { Assert(Ptr.CallI32(Ptr.Resolve(lib,"wang_embed_value_release"),engine,handle)==0); }
}
fn ListLength(lib:string,engine:ptr,handle:int64,slot:ptr)->int64 {
    Assert(handle!=0);
    Assert(Ptr.CallI32(Ptr.Resolve(lib,"wang_embed_value_len"),engine,handle,slot)==0);
    return Ptr.LoadI64(slot);
}
fn IndexI64(lib:string,engine:ptr,handle:int64,index:int64,value:ptr)->int64 {
    Assert(Ptr.CallI32(Ptr.Resolve(lib,"wang_embed_value_get_index"),engine,handle,index,value)==0);
    Assert(Ptr.LoadI32(value)==2);
    return Ptr.LoadI64(Ptr.Add(value,8));
}
fn PutI64(slot:ptr,value:int64) { Ptr.StoreI32(slot,2);Ptr.StoreI64(Ptr.Add(slot,8),value); }
fn PutHandle(slot:ptr,value:int64) { Ptr.StoreI32(slot,9);Ptr.StoreI64(Ptr.Add(slot,16),value); }
fn main() {
    const args=os.args();
    const lib=args.Get(0);const n=ParseI64(args.Get(1));
    const libc="/usr/lib/libSystem.B.dylib";
    const path=Ptr.ToCstr("gameplay.wanglib");const mode=Ptr.ToCstr("rb");
    const f=Ptr.CallPtr(Ptr.Resolve(libc,"fopen"),path,mode);Assert(!Ptr.IsNull(f));
    const wbc=Ptr.Alloc(n);Assert(Ptr.CallI64(Ptr.Resolve(libc,"fread"),wbc,1,n,f)==n);
    Ptr.CallI32(Ptr.Resolve(libc,"fclose"),f);Ptr.Free(path);Ptr.Free(mode);
    Assert(Ptr.CallI32(Ptr.Resolve(lib,"wang_embed_abi_version"))==2);
    const config=Ptr.Alloc(80);const engineSlot=Ptr.Alloc(8);const value=Ptr.Alloc(48);const lenSlot=Ptr.Alloc(8);
    Ptr.StoreI32(Ptr.Add(config,48),0);Ptr.StoreI32(Ptr.Add(config,52),0);Ptr.StoreI32(Ptr.Add(config,56),1);
    Assert(Ptr.CallI32(Ptr.Resolve(lib,"wang_embed_init"),config,engineSlot)==0);
    const engine=Ptr.LoadPtr(engineSlot);
    Assert(Ptr.CallI32(Ptr.Resolve(lib,"wang_embed_load_bytecode"),engine,wbc,n)==0);Ptr.Free(wbc);
    Call(lib,engine,"","project_frame_api",Ptr.Null(),0,value);
    const frameApi=Ptr.LoadI64(Ptr.Add(value,8));Assert(frameApi==1 || frameApi==2);
    Call(lib,engine,"","project_create",Ptr.Null(),0,value);
    const session=Handle(lib,engine);Assert(session!=0);
    const speedArgs=Ptr.Alloc(96);PutHandle(speedArgs,session);PutI64(Ptr.Add(speedArgs,48),0);
    Call(lib,engine,"","project_speed",speedArgs,2,value);
    const speed=Ptr.LoadI64(Ptr.Add(value,8));Assert(speed>=1 && speed<=4);
    const frameArgs=Ptr.Alloc(144);PutHandle(frameArgs,session);PutI64(Ptr.Add(frameArgs,48),0);PutI64(Ptr.Add(frameArgs,96),0);
    Call(lib,engine,"","project_frame",frameArgs,3,value);
    const frameHandle=Handle(lib,engine);const frameCount=ListLength(lib,engine,frameHandle,lenSlot);
    Assert(frameCount==68);Release(lib,engine,frameHandle);
    const spriteArgs=Ptr.Alloc(144);PutHandle(spriteArgs,session);PutI64(Ptr.Add(spriteArgs,48),1920);PutI64(Ptr.Add(spriteArgs,96),1080);
    Call(lib,engine,"","project_sprites",spriteArgs,3,value);
    const spriteHandle=Handle(lib,engine);const spriteCount=ListLength(lib,engine,spriteHandle,lenSlot);
    Assert(spriteCount>0 && spriteCount%8==0);Release(lib,engine,spriteHandle);

    const vfxModule="src/BePlayerVfx.wang";
    Call(lib,engine,vfxModule,"project_vfx_defaults",Ptr.Null(),0,value);
    const defaults=Handle(lib,engine);const defaultCount=ListLength(lib,engine,defaults,lenSlot);Assert(defaultCount==10);
    const vfxArgs=Ptr.Alloc(9*48);var i:int64=0;
    while(i<9){const configValue=IndexI64(lib,engine,defaults,i+1,value);PutI64(Ptr.Add(vfxArgs,i*48),configValue);i+=1;}
    Release(lib,engine,defaults);
    Call(lib,engine,vfxModule,"project_vfx_create",vfxArgs,9,value);
    const emitter=Handle(lib,engine);Assert(emitter!=0);
    const advanceArgs=Ptr.Alloc(3*48);PutHandle(advanceArgs,emitter);PutI64(Ptr.Add(advanceArgs,48),1);PutI64(Ptr.Add(advanceArgs,96),1);
    Call(lib,engine,vfxModule,"project_vfx_advance",advanceArgs,3,value);
    const tick=Ptr.LoadI64(Ptr.Add(value,8));Assert(tick==1);
    const drawArgs=Ptr.Alloc(48);PutHandle(drawArgs,emitter);
    Call(lib,engine,vfxModule,"project_vfx_draw",drawArgs,1,value);
    const drawHandle=Handle(lib,engine);const drawFields=ListLength(lib,engine,drawHandle,lenSlot);
    Assert(drawFields>0 && drawFields%7==0 && drawFields<=4096*7);Release(lib,engine,drawHandle);
    Call(lib,engine,vfxModule,"project_vfx_hash",drawArgs,1,value);
    const particleHash=Ptr.LoadI64(Ptr.Add(value,8));Assert(particleHash>=0);

    Release(lib,engine,emitter);Release(lib,engine,session);
    Ptr.CallVoid(Ptr.Resolve(lib,"wang_embed_shutdown"),engine);
    Ptr.Free(config);Ptr.Free(engineSlot);Ptr.Free(value);Ptr.Free(lenSlot);
    Ptr.Free(speedArgs);Ptr.Free(frameArgs);Ptr.Free(spriteArgs);Ptr.Free(vfxArgs);Ptr.Free(advanceArgs);Ptr.Free(drawArgs);
    Io.Println("wbc-particle-ok frameApi="+ToString(frameApi)+" speed="+ToString(speed)+
        " frameValues="+ToString(frameCount)+" spriteValues="+ToString(spriteCount)+
        " vfxDefaults="+ToString(defaultCount)+" vfxTick="+ToString(tick)+
        " vfxDrawFields="+ToString(drawFields)+" vfxHash="+ToString(particleHash));
}
'@
[IO.File]::WriteAllText((Join-Path $run 'probe.wang'),$probe,[Text.UTF8Encoding]::new($false))
$old=$PWD.Path
try{
    Push-Location $run
    $probeOutput=@(Invoke-BeProcess -FilePath $wang -ArgumentList @('run','probe.wang','--',$hostEmbed,[string]$wbcBytes) -TimeoutSeconds 90 -MinFreeMiB 1024)
}finally{Pop-Location}
$probeLine=@($probeOutput|Where-Object {([string]$_).Trim().StartsWith('wbc-particle-ok ')})|Select-Object -Last 1
if(!$probeLine -or [string]$probeLine -notmatch 'frameApi=(\d+) speed=(\d+) frameValues=(\d+) spriteValues=(\d+) vfxDefaults=(\d+) vfxTick=(\d+) vfxDrawFields=(\d+) vfxHash=(\d+)'){
    throw 'Exact-tag pure-Wang Embed particle probe returned no structured success record'
}
$abi=[ordered]@{frameApi=[int]$Matches[1];speed=[int]$Matches[2];frameValues=[int]$Matches[3];spriteValues=[int]$Matches[4]
    vfxDefaults=[int]$Matches[5];vfxTick=[int]$Matches[6];vfxDrawFields=[int]$Matches[7];vfxHash=[int64]$Matches[8]}
if($abi.frameApi -notin 1,2 -or $abi.frameValues -ne 68 -or $abi.spriteValues -le 0 -or
   $abi.vfxDefaults -ne 10 -or $abi.vfxTick -ne 1 -or $abi.vfxDrawFields -le 0 -or $abi.vfxDrawFields%7 -ne 0){
    throw 'Exact-tag Wang Embed particle ABI probe failed'
}
[ordered]@{ok=$true;format='be.android-particle-wbc-host/1';wbcEntry=$inventory.entry;wbcTarget=$pack.target
    wangReleaseTag=$embed.wangReleaseTag;wangReleaseCommit=$embed.wangReleaseCommit
    wbcPath=$wbc;wbcBytes=$wbcBytes;wbcSha256=$wbcHash;hostEmbedPath=$hostEmbed;hostEmbedSha256=$hostEmbedHash
    hostAbi=$abi;modules=@($inventory.compiled);noEmulator=$true;systemJdk=$false}|ConvertTo-Json -Compress -Depth 8
