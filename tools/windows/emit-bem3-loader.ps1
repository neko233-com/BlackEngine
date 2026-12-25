# Extract the BE2/BEM3 decoder from emit-host.ps1 into a standalone C++ harness.
# Single source of truth: no copied decoder logic.
param([Parameter(Mandatory)][string]$Out,[switch]$Posix)
$ErrorActionPreference = 'Stop'
$src = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'emit-host.ps1') -Raw
$start = $src.IndexOf('// BE2 optional fixed-size prefix')
$end = $src.IndexOf('struct TextureView {', $start)
if ($start -lt 0 -or $end -lt 0) { throw 'Could not locate BE2/BEM3 decoder block in emit-host.ps1' }
$block = $src.Substring($start, $end - $start)
$header = if ($Posix) { @'
#include <cstdio>
#include <iostream>
#include <cstdint>
#include <cstring>
#include <cmath>
#include <vector>
#include <string>
#include <fstream>
#include <algorithm>
#include <initializer_list>
using BYTE = unsigned char;
using DWORD = uint32_t;
using HANDLE = void*;
static bool ReadFile(HANDLE, void*, DWORD, DWORD* n, void*) { *n=0; return false; }
static bool mesh_size(DWORD size) { return size>=216 && size<=138674680; }
struct WValue { int64_t i; static WValue integer(int64_t v) { return {v}; } };
static WValue fn_m0__windows_step(std::initializer_list<WValue>) { return {0}; }
'@ } else { @'
#include <cstdio>
#include <iostream>
#include <cstdint>
#include <cstring>
#include <cmath>
#include <vector>
#include <string>
#include <fstream>
#include <algorithm>
#include <windows.h>
using BYTE = unsigned char;
static bool mesh_size(DWORD size) { return size>=216 && size<=138674680; }
struct WValue { int64_t i; static WValue integer(int64_t v) { return {v}; } };
static WValue fn_m0__windows_step(std::initializer_list<WValue>) { return {0}; }
'@ }
$main = @'
int main(int argc, char** argv) {
    if (argc < 3) { std::cerr << "usage: bem3-loader <be2> <bem3>\n"; return 2; }
    auto read = [](const char* path) {
        std::ifstream f(path, std::ios::binary);
        return std::vector<BYTE>((std::istreambuf_iterator<char>(f)), std::istreambuf_iterator<char>());
    };
    auto a = read(argv[1]), b = read(argv[2]);
    std::vector<float> fa, fb;
    Behavior ba, bb;
    if (!decode_mesh_bytes(a.data(), DWORD(a.size()), fa, ba) ||
        !decode_mesh_bytes(b.data(), DWORD(b.size()), fb, bb) ||
        fa != fb || ba.key != bb.key || fa.empty()) {
        std::cerr << "cpp-bem3-ok FAILED parity\n"; return 1;
    }
    // Synthetic 65537-triangle BEM3 container with behavior prefix.
    const DWORD tris = 65537, prefix = 120, chunks = 2, first = 65536;
    std::vector<BYTE> big(24 + prefix*4 + chunks*4 + tris*132, 0);
    std::memcpy(big.data(), "BEM3", 4);
    auto put = [&](DWORD off, DWORD v) { std::memcpy(big.data()+off, &v, 4); };
    put(4, 1); put(8, 1); put(12, chunks); put(16, tris);
    DWORD at = 24 + prefix*4;
    put(at, first); at += 4;
    for (DWORD i = 0; i < first*33; ++i) if (i % 33 == 6) put(at + i*4, 0x4B7F0000u); // 16777215.f
    at += first*132;
    put(at, 1); at += 4;
    put(at + 6*4, 0x4B7F0000u);
    std::vector<float> fbig;
    Behavior bbig;
    if (!decode_mesh_bytes(big.data(), DWORD(big.size()), fbig, bbig) ||
        fbig.size() != prefix + tris*33) {
        std::cerr << "cpp-bem3-ok FAILED 65537\n"; return 1;
    }
    big[4] = 9;
    std::vector<float> frej;
    Behavior brej;
    if (decode_mesh_bytes(big.data(), DWORD(big.size()), frej, brej)) {
        std::cerr << "cpp-bem3-ok FAILED reject\n"; return 1;
    }
    std::cout << "cpp-bem3-ok fixtures=" << (fa.size() - ba.first()) / 33 << " big=" << tris << "\n";
    return 0;
}
'@
[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Out)) | Out-Null
[IO.File]::WriteAllText($Out, $header + "`n" + $block + "`n" + $main)
"wrote $Out"
