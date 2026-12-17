#requires -Version 7.5
# Windows MSVC execution of the portable C ABI from a fresh iOS export.
# This does not compile Swift/Metal, sign an app or run it on an Apple device.
param([Parameter(Mandatory)][string]$Cases,[Parameter(Mandatory)][string]$Trace)
$ErrorActionPreference='Stop'
if (!$IsWindows -or ![Environment]::Is64BitProcess) { throw 'Requires Windows x64 MSVC' }
if (![IO.Path]::IsPathFullyQualified($Cases) -or ![IO.Path]::IsPathFullyQualified($Trace)) {
    throw 'Cases and Trace must be absolute file paths'
}
if (![IO.File]::Exists($Cases) -or ![IO.Directory]::Exists([IO.Path]::GetDirectoryName($Trace)) -or [IO.Path]::Exists($Trace)) {
    throw 'Provide a cases file and a new trace path in an existing directory'
}
. "$PSScriptRoot/../windows/msvc.ps1"
$tools=Split-Path $PSScriptRoot
$dir=[IO.Directory]::CreateDirectory("$(Split-Path $tools)/build/skill-ios/$([guid]::NewGuid().ToString('N'))").FullName
Write-Host "MSVC export evidence: $dir"
$clock=[Diagnostics.Stopwatch]::StartNew()
# Snapshot the exact input used by this run. Publish the trace only on success.
[IO.File]::Copy($Cases,"$dir/cases.bin")
$bytes=(Get-Item -LiteralPath "$dir/cases.bin").Length
if (!$bytes -or $bytes % 4) { throw 'Expected one or more four-byte skill records' }
$count=[long]($bytes/4)
$project="$dir/game"
& "$tools/new-skill-game.ps1" -Project $project *> "$dir/create.log"
& "$tools/player.ps1" ios -Project $project -OutDir "$dir/ios" *> "$dir/export.log"
$zip="$dir/ios/BlackEngine-iOS.zip"
[IO.Compression.ZipFile]::ExtractToDirectory($zip,"$dir/export")
$player="$dir/export/Player"
$unit=@(Get-ChildItem -LiteralPath $player -Filter '*.cpp' -File)
if ($unit.Count -ne 1) { throw 'Expected a single exported AOT unit' }
$id=(& "$tools/player-identity.ps1" -Project $project).applicationId
if (![IO.File]::ReadAllText("$player/SceneBuild.swift").Contains('static let applicationID = "'+$id+'"')) {
    throw 'Wrong project identity in export'
}
@'
#include "Bridge.h"
#include <cstdio>
#include <fstream>
#include <limits>
#include <memory>

static_assert(sizeof(float)==4 && std::numeric_limits<float>::is_iec559);
#define CHECK(expr) do { if (!(expr)) { std::fprintf(stderr, "case %zu: %s\n",index,#expr); return 1; } } while (0)

int main() {
    size_t index=0;
    std::ifstream cases("cases.bin",std::ios::binary);
    std::ofstream trace("trace.bin",std::ios::binary);
    CHECK(cases && trace);
    CHECK(BEPrepare()==1 && BEGameEnabled()==1 && BESpritesEnabled()==0);
    std::unique_ptr<void,decltype(&BEGameDestroy)> game(BEGameCreate(),BEGameDestroy);
    CHECK(game);
    float pose[68]{};
    // MSVC x64 is little endian. Write 12 contiguous floats per sampled
    // frame (three frames, 144 bytes per input, no header or reset pose).
    auto record=[&](int ticks,int mask) {
        if (BEGameFrame(game.get(),ticks,mask,pose)!=1) return false;
        trace.write(reinterpret_cast<const char*>(pose),12*sizeof(float));
        return trace.good();
    };
    unsigned char row[4];
    while (cases.read(reinterpret_cast<char*>(row),sizeof row)) {
        const auto [speed,hold,held,release]=row;
        CHECK(speed>=1 && speed<=4 && hold>=1 && hold<=8 && held<=63 && release<=63);
        CHECK(BEGameSpeed(game.get(),speed)==1);
        CHECK(BEGameFrame(game.get(),1,128,pose)==1);
        CHECK(record(hold,held+64));
        CHECK(record(1,release));
        CHECK(record(1,64));
        ++index;
    }
    CHECK(index && cases.eof() && !cases.bad() && !cases.gcount());
    trace.close();
    CHECK(trace);
}
'@ | Set-Content -LiteralPath "$dir/probe.cpp" -Encoding utf8NoBOM
Push-Location -LiteralPath $dir
try {
    $compiler="$vc/bin/Hostx64/x64/cl.exe"
    $flags=@('/nologo','/std:c++17','/O2','/DNDEBUG','/DWANG_MODE_APP','/MT','/utf-8','/EHsc',
        "/I$vc/include","/I$include/ucrt","/I$include/shared","/I$include/um","/I$player")
    & $compiler @flags /c /Foplayer.obj $unit[0].FullName *> "$dir/compile.log"
    if ($LASTEXITCODE) { throw "Exported Wang AOT compilation failed: $dir/compile.log" }
    & $compiler @flags /Foprobe.obj /Feprobe.exe probe.cpp player.obj /link /MACHINE:X64 "/LIBPATH:$vc/lib/x64" "/LIBPATH:$lib/ucrt/x64" "/LIBPATH:$lib/um/x64" *> "$dir/link.log"
    if ($LASTEXITCODE) { throw "Driver compilation or link failed: $dir/link.log" }
    $run=[Diagnostics.Stopwatch]::StartNew()
    & "$dir/probe.exe"
    $run.Stop()
    if ($LASTEXITCODE) { throw "C ABI matrix failed with code $LASTEXITCODE" }
} finally { Pop-Location }
$size=(Get-Item -LiteralPath "$dir/trace.bin").Length
if ($size -ne 144*$count) { throw "Expected $count records; got $size bytes" }
[IO.File]::Move("$dir/trace.bin",$Trace)
$summary=[ordered]@{
    format='be.skill-msvc-abi/1';applicationId=$id;cases=$count;caseSha256=(Get-FileHash -LiteralPath "$dir/cases.bin").Hash
    zipSha256=(Get-FileHash -LiteralPath $zip).Hash;trace=$Trace;traceBytes=$size;traceSha256=(Get-FileHash -LiteralPath $Trace).Hash
    executionMs=$run.ElapsedMilliseconds;totalMs=$clock.ElapsedMilliseconds
}
$summary | ConvertTo-Json | Set-Content -LiteralPath "$dir/summary.json"
[pscustomobject]$summary
