#requires -Version 7.7
# Exercise the Windows host's renderer-free C ABI against real Wang WBC.
[CmdletBinding()]
param([string[]]$GameplayModule=@(), [switch]$InteropOnly)
$ErrorActionPreference='Stop'
$root=(Get-Item "$PSScriptRoot/../..").FullName
. "$root/tools/wang.ps1"
$wang=Get-Wang
$run=New-BeRunCache
try {
    if (!$GameplayModule.Count) {
        $GameplayModule=@(foreach ($profile in 'demo2d','demo3d') {
            $project=Join-Path $run.FullName $profile
            & "$root/tools/templates.ps1" -Action Create -Id $profile -ScenePreset gameplay -Project $project | Out-Null
            $stage=Join-Path $run.FullName "$profile-stage"
            [void][IO.Directory]::CreateDirectory($stage)
            Copy-Item -LiteralPath "$root/wang.toml" -Destination $stage
            Copy-Item -LiteralPath "$root/src" -Destination $stage -Recurse
            $modules=Join-Path $run.FullName "$profile-modules"
            $receipt=& "$root/tools/build-wanglib.ps1" -Action Build -Platform windows -Source $project `
                -PlayerEntry "$stage/src/WindowsPlayer.wang" -Speed 2 -Out $modules | ConvertFrom-Json
            if (!$receipt.wbcComplete) { throw "Incomplete Windows $profile WBC: $($receipt.blocked)" }
            Invoke-BeProcess $wang @('check',"$stage/src/WindowsPlayer.wang") 60 -SlotWaitSeconds 20 |
                ForEach-Object { Write-Verbose $_ }
            $prefix=if ($profile -eq 'demo2d') { '2' } else { '3' }
            "$prefix=$(Join-Path $modules 'gameplay.wanglib')"
        })
    }
    $unit=Join-Path $run.FullName 'bridge.cpp'
    $engine=Join-Path $run.FullName 'windows-player.wanglib'
    Invoke-BeProcess $wang @('build-lib',"$root/src/WindowsPlayer.wang",'-o',$engine,'--target','server') 180 -SlotWaitSeconds 20 |
        ForEach-Object { Write-Verbose $_ }
    & "$PSScriptRoot/emit-embed.ps1" -Unit $unit -CoreOnly
    Add-Content -LiteralPath $unit -Encoding utf8NoBOM -Value @'

#include <fstream>
#include <iterator>

static std::vector<uint8_t> read(const char* path) {
    std::ifstream stream(path,std::ios::binary);
    if (!stream) throw std::runtime_error("Missing WBC test image");
    return {std::istreambuf_iterator<char>(stream),std::istreambuf_iterator<char>()};
}
static void require(bool condition,const char* fault) {
    if (!condition) throw std::runtime_error(fault);
}
int main(int argc,char** argv) try {
    if (argc<2) return 2;
    const auto image=read(argv[1]);
    BeWindowsState host;
    host.load(image.data(),image.size());
    require(host.color()==-1,"initial tint");
    host.update("131584",false);
    require(host.color()==131584,"updated tint");
    host.update("invalid",false);
    require(host.color()==131584,"rejected tint");
    host.update("",true);
    require(host.color()==-1,"cleared tint");
    host.observe("active.bemesh",true,216,1,10);
    host.observe("active.bemesh",true,216,2,11);
    require(host.metric(0)==1 && host.metric(1)==1,"resource watcher");
    require(host.step(65536LL*360,1,0,0,0,0,0,1)==(65536LL*360+361)*256,"fixed tick");
    require(host.angle(17)>0,"presentation clock");
    for (int index=2;index<argc;++index) {
        const std::string argument=argv[index];
        require(argument.size()>2 && argument[1]=='=' && (argument[0]=='2' || argument[0]=='3'),"expected 2=path or 3=path");
        const auto program=read(argument.c_str()+2);
        const bool spritesGame=argument[0]=='2';
        BeGameOwner game(spritesGame,true), unchanged(spritesGame,false);
        game.load(program.data(),program.size());
        unchanged.load(program.data(),program.size());
        require(game.speed(4) && game.speed(0) && !game.speed(5),"game speed protocol");
        float before[68]{}, after[68]{}, baseline[68]{};
        require(game.frame(0,0,before) && game.frame(8,4,after),"game frame protocol");
        require(std::memcmp(before,after,sizeof(before))!=0,"gameplay advanced");
        require(unchanged.frame(8,4,baseline) && std::memcmp(after,baseline,sizeof(after))==0,"baked speed restored");
        require(game.speed(1) && unchanged.speed(4) && game.frame(8,4,after) && unchanged.frame(8,4,baseline),"speed overrides applied");
        require(std::memcmp(after,baseline,sizeof(after))!=0,"speed overrides change consumed ticks");
        require(!game.frame(9,0,after),"rejected tick count");
        if (spritesGame) {
            float sprites[8192]{};
            require(game.sprites(1920,1080,sprites)>0,"nonempty sprite batch");
            require(game.sprites(1920,1080,sprites)>0,"batch survives temporary handle release");
        }
    }
    std::cout << "PASS Windows Player Wang Embed bridge: state, games=" << argc-2 << '\n';
    return 0;
} catch (const std::exception& error) {
    std::cerr << error.what() << '\n';
    return 1;
}
'@
    if ($IsMacOS) {
        $apple=& "$root/tools/apple/build-embed.ps1" -Action Status | ConvertFrom-Json
        $library=($apple.targets | Where-Object triple -CEQ 'aarch64-apple-darwin').library
        if (!$apple.manifestValid -or !$apple.headerValid -or !$apple.hashesValid -or !$library -or $apple.abiVersion -ne 2) {
            throw "Invalid Apple Embed libraries or ABI: $($apple.reason)"
        }
        if (!$apple.installed) {
            if (!$InteropOnly -or $apple.reason -cne "compiler-hash-mismatch") { throw "Apple Embed release mismatch: $($apple.reason)" }
            Write-Warning "Headless WBC interoperability only. Release compiler hash mismatch."
        }
        $compiler=(Get-Command clang++ -CommandType Application -ErrorAction Stop).Source
        $exe=Join-Path $run.FullName 'bridge'
        Invoke-BeProcess $compiler @('-std=c++17','-Wall','-Wextra','-Werror',"-I$root/tools/ios",$unit,$library,
            '-lresolv','-framework','Security','-framework','CoreFoundation','-o',$exe) 120 -SlotWaitSeconds 20
    } elseif ($IsWindows) {
        $embed=& "$PSScriptRoot/build-embed.ps1" -Action Ensure
        . "$PSScriptRoot/msvc.ps1"
        $exe=Join-Path $run.FullName 'bridge.exe'
        Invoke-BeProcess "$vc/bin/Hostx64/x64/cl.exe" (@('/nologo','/std:c++17','/MT','/EHsc',"/I$root/tools/ios",
            "/I$vc/include","/I$include/ucrt","/I$include/shared","/I$include/um",
            "/Fo$($run.FullName)/bridge.obj","/Fe$exe",$unit,$embed.library,'/link',
            "/LIBPATH:$vc/lib/x64","/LIBPATH:$lib/ucrt/x64","/LIBPATH:$lib/um/x64")+$embed.nativeLibraries) 120 -SlotWaitSeconds 20
    } else { throw 'The Windows Embed bridge test requires Windows x64 or macOS arm64' }
    Invoke-BeProcess $exe (@($engine)+$GameplayModule) 90 -SlotWaitSeconds 20
} finally { Close-BeRunCache $run }
