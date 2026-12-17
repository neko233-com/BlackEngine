#requires -Version 7.5
# Compare two trusted Wang compilers with identical release flags, games and input.
param(
    [Parameter(Mandatory)][string]$Baseline,
    [string]$Candidate=$env:WANG_EXE,
    [string]$SpritesProject="$PSScriptRoot/../build/garden-v2",
    [string]$WorldProject="$PSScriptRoot/../build/islands",
    [ValidateRange(360,3600)][int]$Frames=1200,
    [ValidateRange(3,15)][int]$Rounds=5,
    [ValidateRange(0,100)][int]$MinAllocationSaving=0
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
if (!$IsWindows) {throw 'Requires Windows x64 and MSVC'}
. "$PSScriptRoot/windows/msvc.ps1"
. "$PSScriptRoot/wang.ps1"
if (!$Candidate) {$Candidate=Get-Wang}
$compilers=[ordered]@{before=(Get-Item -LiteralPath $Baseline).FullName; after=(Get-Item -LiteralPath $Candidate).FullName}
$root=Split-Path $PSScriptRoot
$proof=[IO.Directory]::CreateDirectory("$root/build/game-budget/$([guid]::NewGuid().ToString('N'))").FullName
"Gameplay budget: $proof"
$probe=@'
#include <new>
#include <chrono>
#include <fstream>
// Count replaceable scalar and array new requests. Includes the standard
// containers used by the generated code. Not malloc, OS, GPU or aligned new.
static unsigned long long calls, requested, released;
static bool recording;
void* operator new(size_t n) {
    void* p=std::malloc(n?n:1);
    if(!p) throw std::bad_alloc();
    if(recording) { ++calls; requested+=n; }
    return p;
}
void operator delete(void* p) noexcept {
    if(recording && p) ++released;
    std::free(p);
}
void operator delete(void* p,size_t) noexcept { ::operator delete(p); }
void* operator new[](size_t n) { return ::operator new(n); }
void operator delete[](void* p) noexcept { ::operator delete(p); }
void operator delete[](void* p,size_t) noexcept { ::operator delete(p); }

using Clock=std::chrono::steady_clock;
static void check(bool ok) { if(!ok) throw std::runtime_error("Invalid gameplay probe"); }
static void run(int frames,std::ofstream* trace,bool measure) {
    float pose[68]={}, batch[8192];
    void* game=BEGameCreate();
    check(game!=nullptr);
    int peak=0, changes=0;
    double totalUs=0;
    std::vector<double> timings;
    timings.reserve(frames);
    const int warmup=120;
    for(int frame=-warmup;frame<frames;++frame) {
        const int i=frame<0?frame+warmup:frame;
        const int step=i%600;
        int keys=step<24?2:step==24?64:((step/60)%4==0?2:(step/60)%4==1?8:(step/60)%4==2?1:4);
#ifdef BE_PROJECT_SPRITES
        if(pose[2]==1) keys|=16;
        if(pose[2]==2) keys=128;
#else
        if(step>24 && step%100<12) keys|=32;
#endif
        if(frame==0 || step==599) keys=128;
        if(frame==0 || step==300) check(BEGameSpeed(game,step==300?2:1));
        float prev=pose[4];
        const bool timed=measure && frame>=0;
        if(!measure && frame>=0) recording=true;
        auto start=timed?Clock::now():Clock::time_point{};
        check(BEGameFrame(game,1,keys,pose)==1);
        int n=0;
#ifdef BE_PROJECT_SPRITES
        n=BEGameSprites(game,1920,1080,batch);
        check(n>0 && n<=1024);
#endif
        if(timed) {
            auto us=std::chrono::duration<double,std::micro>(Clock::now()-start).count();
            totalUs+=us;
            timings.push_back(us);
        }
        recording=false;
        if(frame<0) continue;
        changes+=pose[4]!=prev;
        peak=std::max(n,peak);
        if(trace) {
            trace->write(reinterpret_cast<char*>(pose),sizeof(pose));
            trace->write(reinterpret_cast<char*>(&n),sizeof(n));
            if(n) trace->write(reinterpret_cast<char*>(batch),n*32);
            if(i%30==0 || frame+1==frames) {
                int len=BEGameSnapshot(game,nullptr,0);
                check(len>0);
                std::vector<unsigned char> data(len);
                check(BEGameSnapshot(game,data.data(),len)==len);
                trace->write(reinterpret_cast<char*>(&len),sizeof(len));
                trace->write(reinterpret_cast<char*>(data.data()),len);
            }
            check(trace->good());
        }
    }
    BEGameDestroy(game);
    check(changes>10);
    std::cout<<"{\"frames\":"<<frames<<",\"moved\":"<<changes<<",\"peakSprites\":"<<peak;
    if(measure) {
        std::sort(timings.begin(),timings.end());
        std::cout<<",\"meanUs\":"<<totalUs/frames<<",\"p95Us\":"<<timings[(frames*95-1)/100];
    } else {
        std::cout<<",\"newCalls\":"<<calls<<",\"newBytes\":"<<requested<<",\"deleteCalls\":"<<released;
    }
    std::cout<<"}\n";
}
int main(int argc, char** argv) {
    try {
        w_register_interfaces(); w_register_readonly_fields(); w_init_globals();
        check(argc==2 || argc==3);
        int frames=std::stoi(argv[1]);
        if(argc==3) {
            std::ofstream trace(argv[2],std::ios::binary);
            run(frames,&trace,false);
            trace.close(); check(trace.good());
        } else run(frames,nullptr,true);
        return 0;
    } catch(const std::exception& ex) { std::cerr<<ex.what()<<"\n"; return 1; }
}
'@
function Compile([string]$Project,[string]$Bin,[string]$Dir,$Layout) {
    $null=[IO.Directory]::CreateDirectory("$Dir/src")
    $entry="$Dir/src/windows_player.wang"
    [IO.File]::WriteAllText($entry,'@version("1")'+[char]10+'fn main() {}'+[char]10)
    & "$PSScriptRoot/stage-game.ps1" -Stage $Dir -Entry $entry -Project $Project -Speed 1 -GameplayOnly
    if ((& "$PSScriptRoot/reload-schema.ps1" -Source "$Dir/src/project" -PackageRoot $Dir).Digest -cne $Layout.Digest) {throw 'Source changed'}
    & $Bin build-cpp $entry --mode app --no-plugins --emit-cpp -o $Dir
    if ($LASTEXITCODE) {throw 'Wang compilation failed'}
    $unit=(Get-ChildItem -LiteralPath $Dir -File -Filter '*.cpp').FullName
    $source=[IO.File]::ReadAllText($unit)
    $main=$source.LastIndexOf('int main(int argc, char** argv)')
    if ($main -lt 1) {throw 'Unsupported game entry ABI'}
    [IO.File]::WriteAllText($unit,$source.Substring(0,$main))
    & "$PSScriptRoot/emit-game.ps1" -Unit $unit -HotSchema $Layout.Schema
    Add-Content -LiteralPath $unit -Value $probe -Encoding utf8NoBOM
    $flags=@('/nologo','/std:c++17','/O2','/DNDEBUG','/DWANG_MODE_APP','/MT','/utf-8','/EHsc',
        "/I$vc/include","/I$include/ucrt","/I$include/shared","/I$include/um",
        "/Fo$Dir/probe.obj","/Fe$Dir/probe.exe",$unit,'/link','/OPT:REF',
        "/LIBPATH:$vc/lib/x64","/LIBPATH:$lib/ucrt/x64","/LIBPATH:$lib/um/x64")
    & "$vc/bin/Hostx64/x64/cl.exe" @flags
    if ($LASTEXITCODE) {throw 'Native compilation failed'}
}
function Median($Data) {
    $sorted=@($Data|Sort-Object)
    ($sorted[[Math]::Floor(($sorted.Count-1)/2)]+$sorted[[Math]::Floor($sorted.Count/2)])/2
}
foreach($template in 'demo2d','demo3d') {
    $game=if ($template -ceq 'demo2d') {$SpritesProject} else {$WorldProject}
    $meta=Get-Content -Raw -LiteralPath "$game/blackengine.project.json" | ConvertFrom-Json
    if ($meta.template -cne $template) {throw 'Expected both gameplay templates'}
    $layout=& "$PSScriptRoot/reload-schema.ps1" -Source "$game/src" -PackageRoot $game
    $work=[IO.Directory]::CreateTempSubdirectory('be-cost-')
    $report=[ordered]@{format='be.game-cost/1';template=$template;source=$layout.Digest;frames=$Frames;warmup=120;rounds=$Rounds}
    try {
        foreach($key in $compilers.Keys) {
            $dir="$($work.FullName)/$key"
            $bin=$compilers[$key]
            Compile $game $bin $dir $layout
            $row=& "$dir/probe.exe" $Frames "$dir/trace.bin"
            if ($LASTEXITCODE) {throw 'Game trace failed'}
            $stats=$row|ConvertFrom-Json -AsHashtable
            $stats.compiler=(Get-FileHash -LiteralPath $bin).Hash
            $stats.trace=(Get-FileHash -LiteralPath "$dir/trace.bin").Hash
            $stats.meanUs=@()
            $stats.p95Us=@()
            $report[$key]=$stats
        }
        if ($report.before.trace -cne $report.after.trace) {throw "Frame/state divergence: $template"}
        for ($i=0;$i -lt $Rounds;$i++) {
            $order=if ($i%2) {'after','before'} else {'before','after'}
            foreach ($key in $order) {
                $row=& "$($work.FullName)/$key/probe.exe" $Frames
                if ($LASTEXITCODE) {throw 'Game timing failed'}
                $timing=$row|ConvertFrom-Json
                $report[$key].meanUs+=$timing.meanUs
                $report[$key].p95Us+=$timing.p95Us
            }
        }
        foreach ($key in $compilers.Keys) {
            $stats=$report[$key]
            $stats.medianMeanUs=Median $stats.meanUs
            $stats.medianP95Us=Median $stats.p95Us
        }
        $report.newReductionPct=[Math]::Round(100*(1-$report.after.newCalls/$report.before.newCalls),2)
        $report.timeReductionPct=[Math]::Round(100*(1-$report.after.medianMeanUs/$report.before.medianMeanUs),2)
        $report|ConvertTo-Json -Depth 6|Set-Content -LiteralPath "$proof/$template.json"
        "$template frames=$Frames trace=$($report.after.trace) new/mean time reduction=$($report.newReductionPct)%/$($report.timeReductionPct)%"
        if ($report.newReductionPct -lt $MinAllocationSaving) {throw 'Allocation target not met'}
    } finally { $work.Delete($true) }
}
