#requires -Version 7.7
# Resolve explicitly prepared Rust binaries without invoking Rustup proxies.
# This is an operational isolation guard, not a sandbox for hostile tools.
function Test-BeRustPathOverlap([string]$A,[string]$B) {
    $a=[IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetFullPath($A))
    $b=[IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetFullPath($B))
    $cmp=[StringComparison]::OrdinalIgnoreCase
    return $a.Equals($b,$cmp) -or $a.StartsWith($b+[IO.Path]::DirectorySeparatorChar,$cmp) -or
        $b.StartsWith($a+[IO.Path]::DirectorySeparatorChar,$cmp)
}
function Get-BePlainRustDirectory([string]$Path) {
    if (![IO.Path]::IsPathFullyQualified($Path)) { throw 'Rust isolation paths must be absolute' }
    $item=Get-Item -LiteralPath ([IO.Path]::GetFullPath($Path)) -Force -ErrorAction Stop
    if (!$item.PSIsContainer) { throw 'Rust isolation directory is not a directory' }
    for ($part=$item; $null -ne $part; $part=$part.Parent) {
        if ($part.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Rust isolation directory ancestry must not contain links' }
    }
    return $item.FullName
}
function Get-BeWindowsIsolatedRust([string]$Root,[string]$Toolchain,[string]$CargoSha256,[string]$RustcSha256) {
    if (!$Root -or !$Toolchain -or $Toolchain -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9_.-]{0,127}\z' -or $Toolchain -in '.','..') {
        throw 'Set BE_WINDOWS_ISOLATED_RUST_ROOT and BE_WINDOWS_RUST_TOOLCHAIN to an explicitly prepared isolated toolchain'
    }
    $root=Get-BePlainRustDirectory $Root
    if ([IO.Path]::GetPathRoot($root).TrimEnd('\','/') -ieq $root.TrimEnd('\','/')) { throw 'Rust isolation root must not be a volume root' }
    $protected=@((Join-Path $HOME '.rustup'),(Join-Path $HOME '.cargo'))
    foreach ($name in 'RUSTUP_HOME','CARGO_HOME') {
        $configured=[Environment]::GetEnvironmentVariable($name,'Process')
        if ($configured) {
            if (![IO.Path]::IsPathFullyQualified($configured)) { throw "Existing $name must be absolute" }
            $protected+=$configured
        }
    }
    foreach ($path in $protected) {
        if (Test-BeRustPathOverlap $root $path) { throw 'Rust isolation root overlaps a user Rust home' }
    }
    $rustup=Get-BePlainRustDirectory (Join-Path $root 'rustup')
    $cargoHome=Get-BePlainRustDirectory (Join-Path $root 'cargo')
    $chain=Get-BePlainRustDirectory (Join-Path $rustup "toolchains/$Toolchain")
    $bin=Get-BePlainRustDirectory (Join-Path $chain 'bin')
    $target=Get-BePlainRustDirectory (Join-Path $chain 'lib/rustlib/x86_64-pc-windows-msvc/lib')
    if ($CargoSha256 -cnotmatch '\A[0-9a-f]{64}\z' -or $RustcSha256 -cnotmatch '\A[0-9a-f]{64}\z') {
        throw 'Supply independently verified lowercase SHA-256 values for both direct Rust binaries'
    }
    $rustlib=Get-BePlainRustDirectory (Join-Path $chain 'lib/rustlib')
    foreach ($record in @(
        @('components',@('cargo-x86_64-pc-windows-msvc','rustc-x86_64-pc-windows-msvc','rust-std-x86_64-pc-windows-msvc')),
        @('manifest-cargo-x86_64-pc-windows-msvc',@('file:bin/cargo.exe')),
        @('manifest-rustc-x86_64-pc-windows-msvc',@('file:bin/rustc.exe'))
    )) {
        $file=Get-Item -LiteralPath (Join-Path $rustlib $record[0]) -Force -ErrorAction Stop
        if ($file.PSIsContainer -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $file.Length -gt 1MB) { throw 'Invalid Rust toolchain component manifest' }
        $lines=[IO.File]::ReadAllLines($file.FullName)
        foreach ($line in $record[1]) { if ($lines -cnotcontains $line) { throw 'Incomplete Rust toolchain component manifest' } }
    }
    if (@(Get-ChildItem -LiteralPath $target -File -Filter 'libstd-*.rlib').Count -eq 0) { throw 'Missing installed MSVC Rust standard library' }
    foreach ($name in 'cargo.exe','rustc.exe') {
        $file=Get-Item -LiteralPath (Join-Path $bin $name) -Force -ErrorAction Stop
        if ($file.PSIsContainer -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Invalid direct Rust tool: $name" }
    }
    $cargo=Join-Path $bin 'cargo.exe'; $rustc=Join-Path $bin 'rustc.exe'
    $cargoHash=(Get-FileHash -LiteralPath $cargo -Algorithm SHA256).Hash.ToLowerInvariant()
    $rustcHash=(Get-FileHash -LiteralPath $rustc -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($cargoHash -cne $CargoSha256 -or $rustcHash -cne $RustcSha256) { throw 'Direct Rust binary SHA-256 does not match the verified input' }
    if ($cargoHash -ceq $rustcHash) {
        throw 'Cargo and rustc must be direct toolchain binaries, not identical Rustup proxies'
    }
    foreach ($file in $cargo,$rustc) {
        $stream=[IO.File]::OpenRead($file)
        try {
            if ($stream.Length -lt 70 -or $stream.ReadByte() -ne 0x4d -or $stream.ReadByte() -ne 0x5a) { throw 'Expected an x64 Windows PE Rust executable' }
            $reader=[IO.BinaryReader]::new($stream)
            $stream.Position=0x3c; $offset=$reader.ReadUInt32()
            if ($offset -lt 64 -or $offset -gt $stream.Length-6) { throw 'Invalid Windows PE offset' }
            $stream.Position=$offset
            if ($reader.ReadUInt32() -ne 0x4550 -or $reader.ReadUInt16() -ne 0x8664) { throw 'Expected an x64 Windows PE Rust executable' }
        }
        finally { $stream.Dispose() }
    }
    $proxies=@((Join-Path $HOME '.cargo/bin/rustup.exe'),(Join-Path $cargoHome 'bin/rustup.exe'))
    if ($env:CARGO_HOME) { $proxies+=(Join-Path $env:CARGO_HOME 'bin/rustup.exe') }
    foreach ($proxy in $proxies) {
        if ([IO.File]::Exists($proxy)) {
            $hash=(Get-FileHash -LiteralPath $proxy -Algorithm SHA256).Hash.ToLowerInvariant()
            if ($hash -ceq $cargoHash -or $hash -ceq $rustcHash) { throw 'Selected Rust binary matches a known Rustup proxy' }
        }
    }
    return [pscustomobject]@{Root=$root;RustupHome=$rustup;CargoHome=$cargoHome;Toolchain=$chain;Bin=$bin;Cargo=$cargo;Rustc=$rustc;Target=$target}
}

# This guard prevents accidental Rustup sync and Cargo fetching; it does not
# sandbox trusted source code or block explicit networking outside Cargo.
function Invoke-BeWindowsIsolatedRust([object]$Rust,[string]$Executable,[string[]]$Arguments,
    [string]$Directory,[string]$PrefixPath,[hashtable]$Extra=@{},[int]$TimeoutSeconds=1200) {
    if ($Executable -ieq $Rust.Cargo) {
        if (!$Arguments.Count -or $Arguments[0] -cne 'rustc' -or $Arguments -cnotcontains '--locked' -or $Arguments -cnotcontains '--offline') {
            throw 'Windows Embed Cargo must use rustc --locked --offline'
        }
    } elseif ($Executable -ieq $Rust.Rustc) {
        if ($Arguments.Count -ne 2 -or $Arguments[0] -cne '--print' -or $Arguments[1] -cne 'sysroot') { throw 'Unexpected isolated rustc query' }
    } else { throw 'Unexpected isolated Rust executable' }
    $variables=@{}
    foreach ($key in $Extra.Keys) { $variables[$key]=$Extra[$key] }
    $variables.CARGO_HOME=$Rust.CargoHome
    $variables.RUSTUP_HOME=$Rust.RustupHome
    $variables.RUSTUP_TOOLCHAIN=$Rust.Toolchain
    $variables.RUSTC=$Rust.Rustc
    $variables.RUSTC_WRAPPER=$null
    $variables.RUSTC_WORKSPACE_WRAPPER=$null
    $variables.CARGO_BUILD_RUSTC=$null
    $variables.CARGO_BUILD_RUSTC_WRAPPER=$null
    $variables.CARGO_BUILD_RUSTC_WORKSPACE_WRAPPER=$null
    $variables.RUSTFLAGS=$null
    $variables.CARGO_BUILD_RUSTFLAGS=$null
    $variables.RUSTC_BOOTSTRAP=$null
    if (!$variables.ContainsKey('CARGO_ENCODED_RUSTFLAGS')) { $variables.CARGO_ENCODED_RUSTFLAGS=$null }
    $variables.CARGO_NET_OFFLINE='true'
    $variables.PATH=$Rust.Bin+[IO.Path]::PathSeparator+$PrefixPath+[IO.Path]::PathSeparator+$env:PATH
    $original=@{}
    foreach ($key in $variables.Keys) { $original[$key]=[Environment]::GetEnvironmentVariable($key,'Process') }
    $pushed=$false
    try {
        foreach ($key in $variables.Keys) { [Environment]::SetEnvironmentVariable($key,$variables[$key],'Process') }
        Push-Location -LiteralPath $Directory
        $pushed=$true
        Invoke-BeProcess $Executable $Arguments $TimeoutSeconds -SlotWaitSeconds 30
    } finally {
        if ($pushed) { Pop-Location }
        foreach ($key in $variables.Keys) { [Environment]::SetEnvironmentVariable($key,$original[$key],'Process') }
    }
}
