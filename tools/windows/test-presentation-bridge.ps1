#requires -Version 7.7
# Execute the emitted Windows Player's platform-neutral admission boundary
# against the approved macOS SDK. Windows HTTP/NTFS and GPU need native tests.
[CmdletBinding()]
param([switch]$InteropOnly)
$ErrorActionPreference='Stop'
if (!$InteropOnly -or !$IsMacOS -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'Arm64') {
    throw 'Use -InteropOnly on macOS arm64 for the renderer-free Windows presentation bridge proof'
}
$root=(Get-Item "$PSScriptRoot/../..").FullName
. "$root/tools/wang.ps1"
$wang=Get-Wang
$compilerHash=(Get-FileHash -LiteralPath $wang).Hash.ToLowerInvariant()
$run=New-BeRunCache
try{
    $kit=& "$root/tools/apple/build-embed.ps1" -Action Status | ConvertFrom-Json
    if(!$kit.installed -or !$kit.macosRuntime.valid -or $kit.abiVersion -ne 2 -or
        $kit.compiler.sha256 -cne $compilerHash){
        throw "Approved macOS Wang Embed SDK unavailable ($($kit.reason))"
    }
    $archive=Join-Path $run.FullName 'presentation.wanglib'
    $source="$root/tools/ios/PresentationRuntime.wang"
    $null=Invoke-BeProcess $wang @('check',$source,'--ownership','--strip-editor') 100 -SlotWaitSeconds 25
    $null=Invoke-BeProcess $wang @('build-lib',$source,'--target','server','-o',$archive) 120 -SlotWaitSeconds 25
    if((Get-FileHash -LiteralPath $wang).Hash.ToLowerInvariant() -cne $compilerHash){
        throw 'Wang Release compiler changed while building the presentation test archive'
    }
    $unit=Join-Path $run.FullName 'interop.cpp'
    & "$PSScriptRoot/emit-embed.ps1" -Unit $unit -CoreOnly
    & "$PSScriptRoot/emit-presentation.ps1" -Unit $unit -CoreOnly
    Add-Content -LiteralPath $unit -Encoding utf8NoBOM -Value @'
#include <fstream>
static std::string testRead(const char* path) {
    std::ifstream f(path,std::ios::binary);
    if(!f) throw std::runtime_error("Missing fixture");
    return {std::istreambuf_iterator<char>(f),std::istreambuf_iterator<char>()};
}
static void need(bool condition,const char* message){if(!condition) throw std::runtime_error(message);}
int main(int argc,char** argv) {
    if(argc!=4) return 2;
    try {
        const auto archive=testRead(argv[1]);
        const auto timeline=testRead(argv[2]),director=testRead(argv[3]);
        const std::string post=R"({"format":"be.post/1","enabled":true,"brightness":12,"contrast":300,"saturation":208,"vignette_strength":112,"vignette_radius":120,"bloom_threshold":164,"bloom_strength":96,"tonemap":true})";
        auto bright=post;
        bright.replace(bright.find(":12,"),4,":24,");
        BePresentationRuntime runtime;
        runtime.load(reinterpret_cast<const uint8_t*>(archive.data()),archive.size(),"en");
        need(!runtime.frame(0,0,0).active,"Uninitialized cohort must not render");
        unsigned persisted=0;
        auto save=[&]{++persisted;return true;};
        need(runtime.accept(1,{timeline,director,post},save),"Revision 1 rejected");
        const auto& running=runtime.frame(6,0,0);
        need(running.active && !running.finished && running.grade[1]==12,"Wrong grade at revision 1");
        std::array<float,16> camera{};
        std::copy(std::begin(running.camera),std::end(running.camera),camera.begin());
        need(!runtime.accept(2,{timeline,director,bright},[]{return false;}),"Activated despite failed persistence");
        need(runtime.version()==1 && runtime.frame(0,0,0).grade[1]==12,"Unpersisted cohort changed active state");
        need(!runtime.accept(2,{timeline,director,"{}"},save) && persisted==1,"Semantic reject reached persistence");
        need(runtime.accept(2,{timeline,director,bright},save) && persisted==2,"Valid replace rejected");
        const auto& adopted=runtime.frame(0,0,0);
        need(adopted.active && adopted.grade[1]==24,"Wrong grade at revision 2");
        need(std::equal(camera.begin(),camera.end(),std::begin(adopted.camera)),"Adoption reset the Timeline clock");
        need(!runtime.accept(1,{timeline,director,post},save) && persisted==2,"Stale revision reached persistence");
        std::cout<<"windows-presentation-bridge ok semantic_rejection=true durable_gate=true playhead_retained=true\n";
        return 0;
    } catch(const std::exception& error) {
        std::cerr<<error.what()<<'\n';
        return 1;
    }
}
'@
    $clang=(Get-Command clang++ -CommandType Application | Select-Object -First 1).Source
    $exe=Join-Path $run.FullName 'presentation-interop'
    $runtime=$kit.macosRuntime.path
    $rpath="-Wl,-rpath,$(Split-Path -Parent $runtime)"
    $null=Invoke-BeProcess $clang @('-std=c++17','-Wall','-Wextra','-Werror',"-I$root/tools/ios",$unit,$runtime,$rpath,'-o',$exe) 160 -SlotWaitSeconds 25
    $lesson="$root/examples/cinematic-lessons/signal-pursuit"
    Invoke-BeProcess $exe @($archive,"$lesson/main.cinematic.json","$lesson/main.director.json") 60 -SlotWaitSeconds 25
}finally{
    Close-BeRunCache $run
}
