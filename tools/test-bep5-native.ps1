#requires -Version 7.5
using namespace System.Security.Cryptography
# Signed BPQ1 -> BEP5 native player pack: compile the real BundleData::load
# block from tools/windows/emit-host.ps1 and read back canonical quality words.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$work = Join-Path $root "build/bep5-native/$([guid]::NewGuid().ToString('N'))"
[void][IO.Directory]::CreateDirectory($work)
$key = $null
Push-Location $root
try {
    $cxx = if (Get-Command clang++ -ErrorAction SilentlyContinue) { 'clang++' }
           elseif (Get-Command g++ -ErrorAction SilentlyContinue) { 'g++' }
           else { throw 'No C++17 compiler available' }
    $src = [IO.File]::ReadAllLines((Join-Path $PSScriptRoot 'windows/emit-host.ps1'))
    $start = [Array]::IndexOf($src, 'struct BundleId {')
    $dataStart = [Array]::IndexOf($src, 'struct BundleData {')
    $end = -1
    for ($i = $dataStart; $i -lt $src.Length; ++$i) {
        if ($src[$i] -ceq '};') { $end = $i; break }
    }
    if ($start -lt 0 -or $dataStart -lt 0 -or $end -lt 0) { throw 'Could not locate BundleData in emit-host.ps1' }
    $block = ($src[$start..$end] -join "`n").Replace('return false;', '{std::cerr<<"REJECT@"<<__LINE__<<"\n"; return false;}')
    $stubs = @'
#define BE_PROJECT_GAME 1
#define BE_PROJECT_SPRITES 1
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <vector>
#include <iostream>
typedef unsigned char BYTE;
typedef uint32_t DWORD;
typedef void* HANDLE;
#define BCRYPT_SHA256_ALG_HANDLE 0
static const uint32_t K[64]={
0x428a2f98u,0x71374491u,0xb5c0fbcfu,0xe9b5dba5u,0x3956c25bu,0x59f111f1u,0x923f82a4u,0xab1c5ed5u,
0xd807aa98u,0x12835b01u,0x243185beu,0x550c7dc3u,0x72be5d74u,0x80deb1feu,0x9bdc06a7u,0xc19bf174u,
0xe49b69c1u,0xefbe4786u,0x0fc19dc6u,0x240ca1ccu,0x2de92c6fu,0x4a7484aau,0x5cb0a9dcu,0x76f988dau,
0x983e5152u,0xa831c66du,0xb00327c8u,0xbf597fc7u,0xc6e00bf3u,0xd5a79147u,0x06ca6351u,0x14292967u,
0x27b70a85u,0x2e1b2138u,0x4d2c6dfcu,0x53380d13u,0x650a7354u,0x766a0abbu,0x81c2c92eu,0x92722c85u,
0xa2bfe8a1u,0xa81a664bu,0xc24b8b70u,0xc76c51a3u,0xd192e819u,0xd6990624u,0xf40e3585u,0x106aa070u,
0x19a4c116u,0x1e376c08u,0x2748774cu,0x34b0bcb5u,0x391c0cb3u,0x4ed8aa4au,0x5b9cca4fu,0x682e6ff3u,
0x748f82eeu,0x78a5636fu,0x84c87814u,0x8cc70208u,0x90befffau,0xa4506cebu,0xbef9a3f7u,0xc67178f2u};
static uint32_t rr(uint32_t x,int n){return (x>>n)|(x<<(32-n));}
static int BCryptHash(int,void*,DWORD,const BYTE* p,DWORD n,BYTE* out,DWORD) {
    uint32_t h[8]={0x6a09e667u,0xbb67ae85u,0x3c6ef372u,0xa54ff53au,0x510e527fu,0x9b05688cu,0x1f83d9abu,0x5be0cd19u};
    uint64_t total=n;
    DWORD blocks=((n+9+63)/64)*64;
    BYTE* buf=new BYTE[blocks]();
    std::memcpy(buf,p,n); buf[n]=0x80;
    for (int i=0;i<8;++i) buf[blocks-1-i]=BYTE((total*8)>>(8*i));
    for (DWORD off=0;off<blocks;off+=64) {
        uint32_t w[64];
        for (int i=0;i<16;++i) w[i]=(uint32_t(buf[off+4*i])<<24)|(uint32_t(buf[off+4*i+1])<<16)|(uint32_t(buf[off+4*i+2])<<8)|uint32_t(buf[off+4*i+3]);
        for (int i=16;i<64;++i) w[i]=w[i-16]+(rr(w[i-15],7)^rr(w[i-15],18)^(w[i-15]>>3))+w[i-7]+(rr(w[i-2],17)^rr(w[i-2],19)^(w[i-2]>>10));
        uint32_t a=h[0],b=h[1],c=h[2],d=h[3],e=h[4],f=h[5],g=h[6],hh=h[7];
        for (int i=0;i<64;++i) {
            uint32_t s1=rr(e,6)^rr(e,11)^rr(e,25), ch=(e&f)^(~e&g);
            uint32_t t1=hh+s1+ch+K[i]+w[i];
            uint32_t s0=rr(a,2)^rr(a,13)^rr(a,22), maj=(a&b)^(a&c)^(b&c);
            uint32_t t2=s0+maj;
            hh=g;g=f;f=e;e=d+t1;d=c;c=b;b=a;a=t1+t2;
        }
        h[0]+=a;h[1]+=b;h[2]+=c;h[3]+=d;h[4]+=e;h[5]+=f;h[6]+=g;h[7]+=hh;
    }
    delete[] buf;
    for (int i=0;i<8;++i) for (int j=0;j<4;++j) out[4*i+j]=BYTE(h[i]>>(24-8*j));
    return 0;
}
static bool ReadFile(HANDLE f,BYTE* buf,DWORD len,DWORD* n,void*) { *n=(DWORD)fread(buf,1,len,(FILE*)f); return *n==len; }
struct Behavior {};
static size_t mesh_size(size_t n) { return n>=216 && (n-84)%132==0; }
static bool decode_mesh_bytes(const BYTE*,DWORD,std::vector<float>&,Behavior&) { return true; }
struct TextureView { int layers=1; bool decode(const BYTE*,DWORD) { return true; } };
struct AudioBank { using Ptr=int*; static Ptr decode(const BYTE*,DWORD n,bool) { return n ? (Ptr)1 : nullptr; } };
static int required_layers(const std::vector<float>&,Behavior&) { return 1; }
'@
    $main = @'
int main(int argc,char** argv) {
    FILE* f=fopen(argv[1],"rb");
    fseek(f,0,SEEK_END); DWORD size=(DWORD)ftell(f); fseek(f,0,SEEK_SET);
    BundleData data; BundleId previous{};
    bool ok=data.load((HANDLE)f,size,previous,true,true);
    fclose(f);
    if (!ok) return 1;
    std::cout<<"kiri-bep5-ok tier="<<data.id.qualityTier<<" mask="<<data.id.qualityMask
             <<" scale="<<data.id.quality[0]<<" gi="<<data.id.quality[6]
             <<" fps="<<data.id.quality[13]<<" emitter="<<(data.id.settings()!=nullptr)<<"\n";
    return 0;
}
'@
    $harness = Join-Path $work 'bep5.cpp'
    $binary = Join-Path $work 'bep5'
    [IO.File]::WriteAllText($harness, $stubs + "`n" + $block + "`n" + $main)
    & $cxx -std=c++17 -O2 $harness -o $binary
    if ($LASTEXITCODE) { throw 'BEP5 harness compile failed' }

    $key = [ECDsa]::Create([ECCurve+NamedCurves]::nistP256)
    [IO.File]::WriteAllBytes("$work/public.der", $key.ExportSubjectPublicKeyInfo())
    $id = 'org.example.app'
    $null = & "$PSScriptRoot/publish-bundle.ps1" -Signer $key -Version 1 -Graph "$root/assets/player.graph.json" `
        -QualityTier 2 -QualityOverrides 'render_scale_percent=80,gi_probes=128' -ApplicationId $id `
        -OutDir "$work/feed" -CookCache "$root/build/graph-cache"
    if ($LASTEXITCODE) { throw 'BPQ1 publish failed' }
    $null = & "$PSScriptRoot/update-bundle.ps1" -SourceDir "$work/feed" -PublicKey "$work/public.der" `
        -ApplicationId $id -Cache "$work/cache" -Bucket 5000 -AssetGroup main
    if ($LASTEXITCODE) { throw 'BEP5 update failed' }
    $pack = [IO.File]::ReadAllBytes("$work/cache/active.bepack")
    $result = & $binary "$work/cache/active.bepack" 2>&1
    if ($LASTEXITCODE -ne 0 -or ($result -join ' ') -cne 'kiri-bep5-ok tier=2 mask=65 scale=80 gi=128 fps=60 emitter=0') {
        throw "BEP5 native load failed: $($result -join ' ')"
    }
    # Corrupt an overridden quality word without breaking SHA or header layout.
    $bad = [byte[]]$pack.Clone()
    [BitConverter]::GetBytes(9999).CopyTo($bad,72)
    $sha = [SHA256]::HashData($bad[0..($bad.Length-33)])
    $sha.CopyTo($bad,$bad.Length-32)
    [IO.File]::WriteAllBytes("$work/corrupt.bepack",$bad)
    $badResult = & $binary "$work/corrupt.bepack" 2>&1
    if ($LASTEXITCODE -eq 0) { throw 'Corrupt BEP5 quality word accepted' }
    [ordered]@{ ok=$true; compiler=$cxx; quality='kiri-bep5-ok tier=2 mask=65 scale=80 gi=128 fps=60 emitter=0'; rejected=1 } |
        ConvertTo-Json -Compress
} finally {
    if ($null -ne $key) { $key.Dispose() }
    Pop-Location
}
