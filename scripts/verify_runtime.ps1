#Requires -Version 5.1
<#
.SYNOPSIS
    Verify that native PE executables carry no managed / vendor runtime imports.

.DESCRIPTION
    Parses the PE import directory directly from the file bytes with .NET
    (no dumpbin, no MSVC, no external tooling) and classifies every imported
    DLL.  Fails when a managed or vendor runtime is imported (CLR, Mono, JVM,
    Node, Python, ...).  CRT imports are reported but do not fail: the point of
    this check is "zero managed runtime at run time", not "zero CRT".

    With no argument the BlackEngine native build is checked:
        build\be\blackengine.exe
    Any number of .exe files or directories (expanded to *.exe) may be passed.

.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File scripts\verify_runtime.ps1

.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File scripts\verify_runtime.ps1 build\be\blackengine.exe build\editor\blackengine.exe
#>
param(
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$Path
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot

# Imported modules that mean a managed / vendor runtime is shipped or required.
# Matched against the bare file name, case-insensitively.
$RuntimePatterns = @(
    '^(clr|coreclr|mscoree|mscorlib|clrjit|hostfxr|hostpolicy|nethost)\.dll$', # .NET / CLR
    '^mono[^\\/]*\.dll$',                                                       # Mono
    '^jvm\.dll$',                                                              # JVM
    '^(libnode|node)\.(dll|exe)$',                                              # Node
    '^(python|libpython)[^\\/]*\.(dll|exe)$',                                   # CPython
    '^(libperl|perl)[^\\/]*\.dll$',                                             # Perl
    '^(libruby|ruby)[^\\/]*\.dll$',                                             # Ruby
    '^(php[^\\/]*|libphp[^\\/]*)\.dll$',                                        # PHP
    '^(lua|luajit)[^\\/]*\.dll$'                                                # Lua
)

# C runtime pieces.  Reported for honesty; never a failure by themselves.
$CrtPatterns = @(
    '^vcruntime[^\\/]*\.dll$',
    '^msvcp[^\\/]*\.dll$',
    '^msvcr[^\\/]*\.dll$',
    '^ucrtbase[^\\/]*\.dll$',
    '^api-ms-win-crt-[^\\/]*\.dll$',
    '^concrt[^\\/]*\.dll$'
)

# Windows system components (not shipped with the app).
$SystemPatterns = @(
    '^(kernel32|kernelbase|user32|gdi32|gdiplus|advapi32|shell32|shlwapi|ole32|oleaut32|combase|comdlg32|comctl32|ws2_32|wsock32|winmm|bcrypt|ncrypt|crypt32|secur32|psapi|dbghelp|iphlpapi|userenv|version|setupapi|imm32|dwmapi|uxtheme|opengl32|d3d[^\\/]*|dxgi|vulkan-1|ntdll|msvcrt)\.dll$',
    '^(api-ms-win-[^\\/]*|ext-ms-win-[^\\/]*)\.dll$'
)

function Get-U16 {
    param([byte[]]$Bytes, [int]$Offset)
    if ($Offset -lt 0 -or $Offset + 2 -gt $Bytes.Length) { throw "read out of bounds (u16 @ $Offset)" }
    [BitConverter]::ToUInt16($Bytes, $Offset)
}

function Get-U32 {
    param([byte[]]$Bytes, [int]$Offset)
    if ($Offset -lt 0 -or $Offset + 4 -gt $Bytes.Length) { throw "read out of bounds (u32 @ $Offset)" }
    [BitConverter]::ToUInt32($Bytes, $Offset)
}

function Convert-RvaToOffset {
    param([object[]]$Sections, [uint32]$Rva)
    foreach ($s in $Sections) {
        $span = [math]::Max([uint64]$s.VirtualSize, [uint64]$s.RawSize)
        if ($Rva -ge $s.VirtualAddress -and [uint64]$Rva -lt ([uint64]$s.VirtualAddress + $span)) {
            return [int]($s.RawPointer + ($Rva - $s.VirtualAddress))
        }
    }
    throw ("RVA 0x{0:X} is not mapped by any PE section" -f $Rva)
}

function Read-CString {
    param([byte[]]$Bytes, [int]$Offset)
    if ($Offset -lt 0 -or $Offset -ge $Bytes.Length) { throw "string offset out of bounds ($Offset)" }
    $end = $Offset
    while ($end -lt $Bytes.Length -and $Bytes[$end] -ne 0) { $end++ }
    [Text.Encoding]::ASCII.GetString($Bytes, $Offset, $end - $Offset)
}

function Read-PEInfo {
    param([Parameter(Mandatory)][string]$FilePath)

    $bytes = [System.IO.File]::ReadAllBytes($FilePath)
    if ($bytes.Length -lt 0x40 -or $bytes[0] -ne 0x4D -or $bytes[1] -ne 0x5A) {
        throw "not a PE file (missing MZ signature): $FilePath"
    }
    $peOff = [int](Get-U32 -Bytes $bytes -Offset 0x3C)
    if ($peOff -lt 0 -or $peOff + 24 -gt $bytes.Length) { throw "bad e_lfanew in $FilePath" }
    if ($bytes[$peOff] -ne 0x50 -or $bytes[$peOff + 1] -ne 0x45 -or
        $bytes[$peOff + 2] -ne 0 -or $bytes[$peOff + 3] -ne 0) {
        throw "not a PE file (missing PE signature): $FilePath"
    }

    $machine      = Get-U16 -Bytes $bytes -Offset ($peOff + 4)
    $sectionCount = [int](Get-U16 -Bytes $bytes -Offset ($peOff + 6))
    $optSize      = [int](Get-U16 -Bytes $bytes -Offset ($peOff + 20))
    $optOff       = $peOff + 24
    $magic        = Get-U16 -Bytes $bytes -Offset $optOff
    switch ($magic) {
        0x10B { $dirOff = $optOff + 96;  $bits = "32" }
        0x20B { $dirOff = $optOff + 112; $bits = "32+" }
        default { throw ("unknown optional header magic 0x{0:X} in {1}" -f $magic, $FilePath) }
    }

    $sections = @()
    $secOff = $optOff + $optSize
    for ($i = 0; $i -lt $sectionCount; $i++) {
        $o = $secOff + $i * 40
        $sections += [pscustomobject]@{
            VirtualSize    = [uint32](Get-U32 -Bytes $bytes -Offset ($o + 8))
            VirtualAddress = [uint32](Get-U32 -Bytes $bytes -Offset ($o + 12))
            RawSize        = [uint32](Get-U32 -Bytes $bytes -Offset ($o + 16))
            RawPointer     = [uint32](Get-U32 -Bytes $bytes -Offset ($o + 20))
        }
    }

    # Data directory [1] = import table.
    $importRva = Get-U32 -Bytes $bytes -Offset ($dirOff + 8)

    $imports = New-Object System.Collections.Generic.List[string]
    if ($importRva -ne 0) {
        $desc = Convert-RvaToOffset -Sections $sections -Rva $importRva
        while ($true) {
            $nameRva    = Get-U32 -Bytes $bytes -Offset ($desc + 12)
            $firstThunk = Get-U32 -Bytes $bytes -Offset ($desc + 16)
            if ($nameRva -eq 0 -and $firstThunk -eq 0) { break }   # null terminator
            if ($nameRva -ne 0) {
                $nameOff = Convert-RvaToOffset -Sections $sections -Rva $nameRva
                $imports.Add((Read-CString -Bytes $bytes -Offset $nameOff))
            }
            $desc += 20
        }
    }

    $machineName = switch ($machine) {
        0x8664 { "x64" }
        0x14C  { "x86" }
        0xAA64 { "arm64" }
        0x1C4  { "arm" }
        default { ("0x{0:X4}" -f $machine) }
    }

    [pscustomobject]@{
        Path    = $FilePath
        Machine = $machineName
        Bits    = $bits
        Imports = $imports
    }
}

function Get-ImportKind {
    param([string]$Name)
    $n = $Name.ToLowerInvariant()
    foreach ($p in $RuntimePatterns) { if ($n -match $p) { return "managed" } }
    foreach ($p in $CrtPatterns)     { if ($n -match $p) { return "crt" } }
    foreach ($p in $SystemPatterns)  { if ($n -match $p) { return "system" } }
    return "other"
}

# ---------------------------------------------------------------------------

if (-not $Path -or $Path.Count -eq 0) {
    $Path = @(Join-Path $root "build\be\blackengine.exe")
}

$targets = New-Object System.Collections.Generic.List[string]
foreach ($p in $Path) {
    $full = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($p)
    if (Test-Path -LiteralPath $full -PathType Container) {
        Get-ChildItem -LiteralPath $full -Filter *.exe -File | ForEach-Object { $targets.Add($_.FullName) }
    }
    elseif (Test-Path -LiteralPath $full -PathType Leaf) {
        $targets.Add($full)
    }
    else {
        throw ("target not found: {0}  (build it first: wang build-bin src\main.wang --backend native --no-plugins -o build\be)" -f $p)
    }
}

if ($targets.Count -eq 0) { throw "no .exe targets found" }

$totalImports = 0
$managedHits  = New-Object System.Collections.Generic.List[string]
$crtHits      = New-Object System.Collections.Generic.List[string]

foreach ($t in $targets) {
    try {
        $info = Read-PEInfo -FilePath $t
    }
    catch {
        Write-Host ("target: {0}" -f $t)
        Write-Host ("  [ERROR] {0}" -f $_.Exception.Message)
        $managedHits.Add("$t : unreadable PE")
        continue
    }

    $rel = $t
    if ($t.StartsWith($root, [StringComparison]::OrdinalIgnoreCase)) {
        $rel = $t.Substring($root.Length).TrimStart('\', '/')
    }
    Write-Host ("target: {0}  ({1}, PE{2})" -f $rel, $info.Machine, $info.Bits)
    if ($info.Imports.Count -eq 0) {
        Write-Host "  (no imported DLLs)"
    }
    foreach ($imp in $info.Imports) {
        $kind = Get-ImportKind -Name $imp
        $totalImports++
        switch ($kind) {
            "managed" { $managedHits.Add("$rel : $imp"); Write-Host ("  [MANAGED] {0}   <- forbidden runtime" -f $imp) }
            "crt"     { $crtHits.Add("$rel : $imp");     Write-Host ("  [crt]     {0}" -f $imp) }
            "system"  { Write-Host ("  [system]  {0}" -f $imp) }
            default   { Write-Host ("  [other]   {0}" -f $imp) }
        }
    }
}

$verdict = if ($managedHits.Count -eq 0) { "PASS" } else { "FAIL" }
Write-Host ("RUNTIME_VERIFY {0} targets={1} imports={2} managed={3} crt={4}" -f $verdict, $targets.Count, $totalImports, $managedHits.Count, $crtHits.Count)

if ($managedHits.Count -gt 0) {
    Write-Host "forbidden runtime imports:"
    foreach ($h in $managedHits) { Write-Host "  $h" }
    exit 1
}

if ($crtHits.Count -gt 0) {
    Write-Host ("note: {0} CRT import(s) present (not a managed runtime; see docs/zero-runtime.md)" -f $crtHits.Count)
}
exit 0
