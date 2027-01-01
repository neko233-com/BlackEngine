# Compile the exact emitted TextureView decoder into a standalone component
# test. Synthetic inputs only. No update/signature code is executed or edited.
#requires -Version 7.5
param([Parameter(Mandatory)][string]$RunDirectory)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/paths.ps1"
$engine=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$runParent=(Get-BeStaticPlainPath (Join-Path $engine 'build/static-two-gpu')).FullName
$run=Get-BeStaticPlainPath $RunDirectory
if($run.Parent.FullName -ine $runParent -or $run.Name -cnotmatch '^run-[a-f0-9]{32}$'){throw 'Invalid owned run'}
$null=Get-BeStaticPlainPath "$run/.owned"; $null=Get-BeStaticPlainPath "$run/evidence.json"; $null=Get-BeStaticPlainPath "$run/emitted-player.cpp"
if((Get-Content -Raw -LiteralPath "$run/.owned") -cne 'static-two-layer-gpu/1'){throw 'Invalid run marker'}
. "$engine/tools/windows/msvc.ps1"
. "$engine/tools/windows/static-two-texture.ps1"
$e=Get-Content -Raw -LiteralPath "$run/evidence.json" | ConvertFrom-Json
if($e.schema -cne 'static-two-layer-gpu/1' -or $e.emitted_source -cnotmatch '^[A-F0-9]{64}$' -or
   (Get-FileHash -LiteralPath "$run/emitted-player.cpp").Hash -cne $e.emitted_source){throw 'Emitted source differs from build evidence'}
$source=[IO.File]::ReadAllText("$run/emitted-player.cpp").Replace("`r`n","`n")
$a=$source.IndexOf('struct TextureView {',[StringComparison]::Ordinal)
$b=$source.IndexOf('    unsigned prepare(BePresentation& gpu) const {',$a,[StringComparison]::Ordinal)
if($a -lt 0 -or $b -lt 0 -or $source.IndexOf('struct TextureView {',$a+1,[StringComparison]::Ordinal) -ge 0){throw 'Decoder extraction failed'}
$view=$source.Substring($a,$b-$a)+"`n};`n"
$prefix=@'
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <cstdint>
#include <cstring>
#include <vector>
#include <iostream>
static DWORD u32le(const BYTE* p) { return DWORD(p[0]) | (DWORD(p[1])<<8) | (DWORD(p[2])<<16) | (DWORD(p[3])<<24); }
'@
$main=@'
static void put(std::vector<BYTE>& a,size_t p,DWORD n) { for(int j=0;j<4;j++) a[p+j]=BYTE(n>>(j*8)); }
static bool decode(const std::vector<BYTE>& a,bool embedded) { TextureView v; return v.decode(a.data(),DWORD(a.size()),embedded); }
int main() {
 std::vector<BYTE> good(48,0); std::memcpy(good.data(),"BTS1",4);put(good,4,2);
 put(good,8,2);put(good,12,1);put(good,16,8);put(good,28,1);put(good,32,2);put(good,36,8);
 std::vector<BYTE> white={'B','T','X','1',1,0,0,0,1,0,0,0,255,255,255,255};
#ifndef BE_STATIC_TWO_TEXTURES
 if(decode(good,true)||decode(good,false)||!decode(white,true)||!decode(white,false)) return 2;
 std::cout<<"PASS default rejects BTS1 and retains BTX1 embedded/external decode\n";return 0;
#else
 if(!decode(good,true)||decode(good,false)||decode(white,true)||decode(white,false)) return 3;
 int checks=0;
 auto bad=[&](std::vector<BYTE> x){++checks;if(decode(x,true)||decode(x,false)) throw 1;};
 auto x=good;x[0]=0;bad(x);x=good;put(x,4,1);bad(x);
 x=good;put(x,8,0);bad(x);x=good;put(x,8,4097);bad(x);x=good;put(x,8,0xffffffffu);bad(x);
 x=good;put(x,12,0);bad(x);x=good;put(x,12,4097);bad(x);
 x=good;put(x,16,0xffffffffu);bad(x);x=good;put(x,16,7);bad(x);
 x=good;put(x,28,0);bad(x);x=good;put(x,28,4097);bad(x);x=good;put(x,32,0);bad(x);
 x=good;put(x,32,4097);bad(x);x=good;put(x,36,7);bad(x);x=good;put(x,36,0xffffffffu);bad(x);
 x=good;x.pop_back();bad(x);x=good;x.push_back(0);bad(x);
 x=good;x.resize(39);bad(x);
 std::vector<BYTE> aggregate(20+33554432+12,0);std::memcpy(aggregate.data(),"BTS1",4);put(aggregate,4,2);
 put(aggregate,8,4096);put(aggregate,12,2048);put(aggregate,16,33554432);
 size_t p=20+33554432;put(aggregate,p,4096);put(aggregate,p+4,1025);put(aggregate,p+8,16793600);bad(aggregate);
 TextureView nullv;if(nullv.decode(nullptr,48,true)) return 4;
 std::cout<<"PASS static embedded-only decoder plus "<<checks<<" malformed/budget cases\n";return 0;
#endif
}
'@
$test=Join-Path $run ('wire-test-'+[guid]::NewGuid().ToString('N')); if([IO.Path]::Exists($test)){throw 'wire-test already exists'}
[IO.Directory]::CreateDirectory($test) | Out-Null
[IO.File]::WriteAllText("$test/decode.cpp",$prefix+"`n"+$view+"`n"+$main,[Text.UTF8Encoding]::new($false))
foreach($mode in 'default','static') {
    $flags=@('/nologo','/std:c++17','/O2','/DNDEBUG','/MT','/EHsc',
        "/I$vc/include", "/I$include/ucrt", "/I$include/shared", "/I$include/um", "/I$include/winrt",
        "/Fo$test/$mode.obj", "/Fe$test/$mode.exe", "$test/decode.cpp", '/link',
        "/LIBPATH:$vc/lib/x64", "/LIBPATH:$lib/ucrt/x64", "/LIBPATH:$lib/um/x64")
    if($mode -eq 'static'){$flags=@('/DBE_STATIC_TWO_TEXTURES=1')+$flags}
    & "$vc/bin/Hostx64/x64/cl.exe" @flags
    if($LASTEXITCODE -ne 0){throw "decoder compile failed: $mode"}
    & "$test/$mode.exe"
    if($LASTEXITCODE -ne 0){throw "decoder test failed: $mode"}
}
# Independently exercise the PowerShell staging validator with synthetic data.
$v=[byte[]]::new(48);[Array]::Copy([Text.Encoding]::ASCII.GetBytes('BTS1'),$v,4)
function Put([byte[]]$bytes,[int]$at,[uint32]$n){[Array]::Copy([BitConverter]::GetBytes($n),0,$bytes,$at,4)}
Put $v 4 2;Put $v 8 2;Put $v 12 1;Put $v 16 8;Put $v 28 1;Put $v 32 2;Put $v 36 8
if((Get-BeStaticTwoTextureDepth $v) -ne 2){throw 'validator rejected valid input'}
foreach($case in @(@(4,1),@(8,0),@(8,4097),@(12,4097),@(16,7),@(28,0),@(32,4097),@(36,7))) {
    $bad=[byte[]]$v.Clone();Put $bad $case[0] $case[1]
    $rejected=$false;try{$null=Get-BeStaticTwoTextureDepth $bad}catch{$rejected=$true};if(!$rejected){throw "validator accepted invalid case $case"}
}
$long=[byte[]]::new(49);[Array]::Copy($v,$long,48)
$rejected=$false;try{$null=Get-BeStaticTwoTextureDepth $long}catch{$rejected=$true};if(!$rejected){throw 'validator accepted trailing byte'}
'PASS staging validator malformed/extents/trailing cases'
