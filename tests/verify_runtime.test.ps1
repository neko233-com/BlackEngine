#Requires -Version 5.1
<#
.SYNOPSIS
    Acceptance test for scripts/verify_runtime.ps1.

.DESCRIPTION
    Runs the verifier three ways:
      1. against the real native build (build\be\blackengine.exe), expecting PASS;
      2. against a synthetic PE that imports only kernel32.dll, expecting PASS;
      3. against a synthetic PE that imports mscoree.dll, expecting FAIL.
    Case 3 is the important one: it proves the managed-runtime detection is not
    a check that can only ever say PASS.

    This is a PowerShell test (the repo test runner is Wang, so it is not picked
    up by "be test"); run it directly:
        powershell -NoProfile -ExecutionPolicy Bypass -File tests\verify_runtime.test.ps1
#>

$ErrorActionPreference = "Stop"
$root   = Split-Path -Parent $PSScriptRoot
$verify = Join-Path $root "scripts\verify_runtime.ps1"
if (-not (Test-Path -LiteralPath $verify)) { throw "verifier not found: $verify" }

$script:failures = 0
function Check {
    param([bool]$Condition, [string]$Message)
    if ($Condition) {
        Write-Host ("ok   : {0}" -f $Message)
    }
    else {
        Write-Host ("FAIL : {0}" -f $Message)
        $script:failures++
    }
}

function Invoke-Verify {
    param([string[]]$Targets)
    $out  = & powershell -NoProfile -ExecutionPolicy Bypass -File $verify @Targets 2>&1
    $text = [string]::Join([Environment]::NewLine, @($out | ForEach-Object { "$_" }))
    [pscustomobject]@{ Output = $text; Code = $LASTEXITCODE }
}

# --- synthetic PE builder ---------------------------------------------------
# Produces a minimal valid PE32+ (one .idata section) whose import directory
# lists the given DLL names.  Enough structure for the verifier's parser.
function New-FakePe {
    param([string[]]$ImportNames, [string]$OutPath)

    $fileSize = 0x400
    $buf = New-Object byte[] $fileSize
    $buf[0] = 0x4D; $buf[1] = 0x5A                                     # MZ
    [BitConverter]::GetBytes([uint32]0x80).CopyTo($buf, 0x3C)          # e_lfanew

    $pe = 0x80
    $buf[$pe] = 0x50; $buf[$pe + 1] = 0x45                             # PE
    [BitConverter]::GetBytes([uint16]0x8664).CopyTo($buf, $pe + 4)     # machine x64
    [BitConverter]::GetBytes([uint16]1).CopyTo($buf, $pe + 6)          # 1 section
    [BitConverter]::GetBytes([uint16]0xF0).CopyTo($buf, $pe + 20)      # optional header size
    [BitConverter]::GetBytes([uint16]0x22).CopyTo($buf, $pe + 22)      # characteristics

    $opt = $pe + 24
    [BitConverter]::GetBytes([uint16]0x20B).CopyTo($buf, $opt)         # PE32+
    [BitConverter]::GetBytes([uint32]0x1000).CopyTo($buf, $opt + 16)   # entry point
    [BitConverter]::GetBytes([uint32]0x1000).CopyTo($buf, $opt + 32)   # section alignment
    [BitConverter]::GetBytes([uint32]0x200).CopyTo($buf, $opt + 36)    # file alignment
    [BitConverter]::GetBytes([uint32]0x2000).CopyTo($buf, $opt + 56)   # size of image
    [BitConverter]::GetBytes([uint32]0x200).CopyTo($buf, $opt + 60)    # size of headers
    [BitConverter]::GetBytes([uint32]16).CopyTo($buf, $opt + 108)      # number of RVA/sizes
    [BitConverter]::GetBytes([uint32]0x1000).CopyTo($buf, $opt + 112 + 8)  # import RVA
    [BitConverter]::GetBytes([uint32]0x100).CopyTo($buf, $opt + 112 + 12)  # import size

    $sec = $opt + 0xF0
    [Text.Encoding]::ASCII.GetBytes(".idata").CopyTo($buf, $sec)
    [BitConverter]::GetBytes([uint32]0x200).CopyTo($buf, $sec + 8)     # virtual size
    [BitConverter]::GetBytes([uint32]0x1000).CopyTo($buf, $sec + 12)   # virtual address
    [BitConverter]::GetBytes([uint32]0x200).CopyTo($buf, $sec + 16)    # raw size
    [BitConverter]::GetBytes([uint32]0x200).CopyTo($buf, $sec + 20)    # raw pointer

    $desc = 0x200
    for ($i = 0; $i -lt $ImportNames.Count; $i++) {
        $nameRva = 0x1050 + $i * 0x20
        [BitConverter]::GetBytes([uint32]$nameRva).CopyTo($buf, $desc + $i * 20 + 12)
        [BitConverter]::GetBytes([uint32]0x1100).CopyTo($buf, $desc + $i * 20 + 16)
        [Text.Encoding]::ASCII.GetBytes($ImportNames[$i] + [char]0).CopyTo($buf, 0x250 + $i * 0x20)
    }
    # null terminator descriptor is already zero-filled
    [IO.File]::WriteAllBytes($OutPath, $buf)
}

$tmp = Join-Path ([IO.Path]::GetTempPath()) ("be-verify-" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $tmp | Out-Null
try {
    Write-Host "== real native build =="
    $exe = Join-Path $root "build\be\blackengine.exe"
    if (Test-Path -LiteralPath $exe) {
        $r = Invoke-Verify -Targets @($exe)
        Check ($r.Code -eq 0) "real build exits 0"
        Check ($r.Output -match "RUNTIME_VERIFY PASS") "real build reports PASS"
    }
    else {
        Write-Host "skip : build\be\blackengine.exe not built"
    }

    Write-Host "== synthetic clean PE (kernel32.dll only) =="
    $clean = Join-Path $tmp "clean.exe"
    New-FakePe -ImportNames @("kernel32.dll") -OutPath $clean
    $r = Invoke-Verify -Targets @($clean)
    Check ($r.Code -eq 0) "clean PE exits 0"
    Check ($r.Output -match "RUNTIME_VERIFY PASS") "clean PE reports PASS"

    Write-Host "== synthetic managed PE (mscoree.dll) =="
    $managed = Join-Path $tmp "managed.exe"
    New-FakePe -ImportNames @("kernel32.dll", "mscoree.dll") -OutPath $managed
    $r = Invoke-Verify -Targets @($managed)
    Check ($r.Code -eq 1) "managed PE exits 1"
    Check ($r.Output -match "RUNTIME_VERIFY FAIL") "managed PE reports FAIL"
    Check ($r.Output -match "mscoree\.dll") "managed PE names the offending import"

    Write-Host "== synthetic coreclr PE (coreclr.dll) =="
    $coreclr = Join-Path $tmp "coreclr.exe"
    New-FakePe -ImportNames @("coreclr.dll") -OutPath $coreclr
    $r = Invoke-Verify -Targets @($coreclr)
    Check ($r.Code -eq 1) "coreclr PE exits 1"
    Check ($r.Output -match "coreclr\.dll") "coreclr PE names the offending import"
}
finally {
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}

if ($script:failures -gt 0) {
    Write-Host ("TEST FAIL ({0} check(s) failed)" -f $script:failures)
    exit 1
}
Write-Host "TEST PASS"
exit 0
