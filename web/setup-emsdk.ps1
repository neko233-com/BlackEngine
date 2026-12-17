#requires -Version 7.5
# Explicit opt-in bootstrap for a local Windows x64 toolchain. The package
# hashes pin the official emsdk release and its Python dependency.
$ErrorActionPreference='Stop'
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne 'X64') {
    throw 'Supply an activated em++ or BE_EMXX on other platforms'
}
$root=Split-Path $PSScriptRoot
$out="$root/build/web/emsdk-4.0.23"
if (Test-Path -LiteralPath $out) {throw "Refusing to overwrite $out"}
$work=[IO.Directory]::CreateDirectory("$root/build/web/sdk-$([guid]::NewGuid().ToString('N'))").FullName
$base='https://storage.googleapis.com/webassembly/emscripten-releases-builds'
function Get-Tool([string]$Url,[string]$File,[string]$Digest,[string]$Dir) {
    Invoke-WebRequest "$base/$Url" -OutFile "$work/$File"
    if ((Get-FileHash -LiteralPath "$work/$File").Hash -ne $Digest) {throw "Hash mismatch for $File"}
    [void][IO.Directory]::CreateDirectory($Dir)
    & tar.exe -xf "$work/$File" -C $Dir
    if ($LASTEXITCODE) {throw "Cannot extract $File"}
}
Get-Tool 'win/aaa43392544d695232b70eda706d751f18980c2a/wasm-binaries.zip' 'emsdk.zip' 'C2E1B9A2EED20F9D5903780B559CE2B384132713F07936512E6D962DD5A5DAE6' $work
Get-Tool 'deps/python-3.13.3-0-win-amd64.zip' 'python.zip' '6FE7A540C6B8B185780467CF7495E884EE62316EC4ABB19E1C735B8A77C62465' "$work/py"
[IO.Directory]::Move($work,$out)
"Emscripten 4.0.23 ready: $out"
