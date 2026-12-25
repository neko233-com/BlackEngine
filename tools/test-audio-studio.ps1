#requires -Version 7.5
# Headless gate for the editor-only AudioStudio: strict ownership, VM/native
# parity, CLI list/bake/synth/validate/peaks, RIFF + non-silent PCM, determinism,
# and the runtime assets/ packaging boundary. Never opens a window.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot
Push-Location $root
try {
    . ./scripts/guard.ps1
    $w = Get-Wang
    $sources = @('src/editor/AudioStudio.wang', 'src/tools/AudioStudioTool.wang', 'tests/AudioStudio.test.wang')
    foreach ($src in $sources) {
        Invoke-BeProcess $w @('check', $src, '--ownership') 60 -SlotWaitSeconds 30 | Out-Null
    }

    $vm = @(Invoke-BeProcess $w @('test', 'tests/AudioStudio.test.wang', '-j', '1') 150 -SlotWaitSeconds 30) -join "`n"
    $native = @(Invoke-BeProcess $w @('test', 'tests/AudioStudio.test.wang', '-j', '1', '--native') 240 -SlotWaitSeconds 30) -join "`n"
    $vmMatch = [regex]::Match($vm, 'result: (\d+) passed, 0 skipped, 0 failed, (\d+) total')
    $nativeMatch = [regex]::Match($native, 'native: (\d+) passed, 0 failed, 0 unsupported')
    if (!$vmMatch.Success -or [int]$vmMatch.Groups[1].Value -ne [int]$vmMatch.Groups[2].Value) {
        throw "AudioStudio VM suite incomplete: $vm"
    }
    if (!$nativeMatch.Success) { throw "AudioStudio native suite incomplete: $native" }
    $vmCount = [int]$vmMatch.Groups[1].Value
    $nativeCount = [int]$nativeMatch.Groups[1].Value
    if ($vmCount -ne 10 -or $nativeCount -ne 10) {
        throw "expected 10 VM and 10 native tests, got $vmCount/$nativeCount"
    }

    $built = Invoke-BeBuildBin -Wang $w -Entry (Join-Path $root 'src/tools/AudioStudioTool.wang') `
        -OutDir (Join-Path $root 'build/audio-studio') -Root $root `
        -ExtraArgs @('--backend', 'native', '--no-plugins') -RequireOwnership `
        -SlotWaitSeconds 30 -TimeoutSeconds 300
    $exe = $built.Exe.FullName

    $catalogLine = (@(Invoke-BeProcess $exe @('catalog') 120 -SlotWaitSeconds 30) -join "`n").Trim()
    $catalog = $catalogLine | ConvertFrom-Json -Depth 32
    if ($catalog.count -ne 24 -or !$catalog.editor_only -or @($catalog.clips).Count -ne 24 -or
        $catalog.packaging -cne 'editor-only-never-runtime') {
        throw 'AudioStudio catalog action returned an invalid built-in manifest'
    }

    function Assert-Wav([string]$Path, [long]$ExpectedSamples) {
        $data = [IO.File]::ReadAllBytes($Path)
        $expectedBytes = 44 + $ExpectedSamples * 2
        if ($data.Length -ne $expectedBytes) { throw "WAV size mismatch: $Path" }
        $head = [Text.Encoding]::ASCII.GetString($data, 0, 4)
        $wave = [Text.Encoding]::ASCII.GetString($data, 8, 4)
        $fmt = [Text.Encoding]::ASCII.GetString($data, 12, 4)
        $chunk = [Text.Encoding]::ASCII.GetString($data, 36, 4)
        if ($head -cne 'RIFF' -or $wave -cne 'WAVE' -or $fmt -cne 'fmt ' -or $chunk -cne 'data') {
            throw "Invalid RIFF/WAVE header: $Path"
        }
        $silent = $true
        for ($i = 44; $i + 1 -lt $data.Length; $i += 2) {
            $sample = [BitConverter]::ToInt16($data, $i)
            if ($sample -ne 0) { $silent = $false; break }
        }
        if ($silent) { throw "Silent PCM output: $Path" }
        return $data.Length
    }

    function Get-TreeDigest([string]$Dir) {
        $sha = [Security.Cryptography.SHA256]::Create()
        try {
            $files = Get-ChildItem -LiteralPath $Dir -File | Sort-Object Name
            foreach ($file in $files) {
                $bytes = [IO.File]::ReadAllBytes($file.FullName)
                [void]$sha.TransformBlock($bytes, 0, $bytes.Length, $null, 0)
                $nameBytes = [Text.Encoding]::UTF8.GetBytes($file.Name + "`n")
                [void]$sha.TransformBlock($nameBytes, 0, $nameBytes.Length, $null, 0)
            }
            [void]$sha.TransformFinalBlock([byte[]]::new(0), 0, 0)
            return [Convert]::ToHexString($sha.Hash).ToLowerInvariant()
        } finally { $sha.Dispose() }
    }

    $lease = New-BeRunCache
    try {
        $dirA = Join-Path $lease.FullName 'bake-a'
        $dirB = Join-Path $lease.FullName 'bake-b'
        $lineA = (@(Invoke-BeProcess $exe @('bake', $dirA) 180 -SlotWaitSeconds 30) -join "`n").Trim() | ConvertFrom-Json
        $lineB = (@(Invoke-BeProcess $exe @('bake', $dirB) 180 -SlotWaitSeconds 30) -join "`n").Trim() | ConvertFrom-Json
        if (!$lineA.ok -or !$lineB.ok -or $lineA.clips -ne 24 -or $lineB.clips -ne 24) {
            throw 'AudioStudio bake action failed'
        }
        $validA = (@(Invoke-BeProcess $exe @('validate', (Join-Path $dirA 'catalog.json')) 180 -SlotWaitSeconds 30) -join "`n").Trim() | ConvertFrom-Json
        if (!$validA.ok -or $validA.clips -ne 24) { throw 'AudioStudio validate action failed' }
        $digestA = Get-TreeDigest $dirA
        $digestB = Get-TreeDigest $dirB
        if ($digestA -cne $digestB) { throw 'AudioStudio bake is not deterministic' }
        foreach ($clip in $catalog.clips) {
            Assert-Wav (Join-Path $dirA $clip.file) ([long]$clip.samples) | Out-Null
        }

        $wav1 = Join-Path $lease.FullName 'synth-1.wav'
        $wav2 = Join-Path $lease.FullName 'synth-2.wav'
        $synth1 = (@(Invoke-BeProcess $exe @('synth', 'laser', '250', '4242', $wav1) 120 -SlotWaitSeconds 30) -join "`n").Trim() | ConvertFrom-Json
        $synth2 = (@(Invoke-BeProcess $exe @('synth', 'laser', '250', '4242', $wav2) 120 -SlotWaitSeconds 30) -join "`n").Trim() | ConvertFrom-Json
        if (!$synth1.ok -or !$synth2.ok -or $synth1.hash -ne $synth2.hash) {
            throw 'AudioStudio synth action is not deterministic'
        }
        Assert-Wav $wav1 ([long]$synth1.samples) | Out-Null
        Assert-Wav $wav2 ([long]$synth2.samples) | Out-Null
        $synthSha1 = (Get-FileHash -LiteralPath $wav1 -Algorithm SHA256).Hash.ToLowerInvariant()
        $synthSha2 = (Get-FileHash -LiteralPath $wav2 -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($synthSha1 -cne $synthSha2) { throw 'Synth WAV bytes differ on repeat' }

        $peaks = (@(Invoke-BeProcess $exe @('peaks', 'explode', '300', '55', '32') 120 -SlotWaitSeconds 30) -join "`n").Trim() | ConvertFrom-Json
        if (!$peaks.ok -or @($peaks.peaks).Count -ne 32) { throw 'AudioStudio peaks action failed' }
        foreach ($v in $peaks.peaks) {
            if ([int]$v -lt 0 -or [int]$v -gt 255) { throw 'Peaks value out of 0..255' }
        }
        if ((@($peaks.peaks) | Measure-Object -Maximum).Maximum -le 0) { throw 'Peaks are all silent' }

        $builtIn = (Join-Path $root 'editor/audio-assets/catalog.json')
        $validBuiltIn = (@(Invoke-BeProcess $exe @('validate', $builtIn) 180 -SlotWaitSeconds 30) -join "`n").Trim() | ConvertFrom-Json
        if (!$validBuiltIn.ok -or $validBuiltIn.clips -ne 24) { throw 'Built-in editor/audio-assets catalog failed validation' }
        foreach ($clip in $catalog.clips) {
            Assert-Wav (Join-Path $root ('editor/audio-assets/' + $clip.file)) ([long]$clip.samples) | Out-Null
        }

        $probe = Join-Path $root 'templates/sources/demo2d/assets/audio-studio-probe'
        $pwshHost = Join-Path $PSHOME $(if ($IsWindows) { 'pwsh.exe' } else { 'pwsh' })
        $refusal = @(& $pwshHost -NoProfile -File ./tools/audio-studio.ps1 bake -OutDir $probe 2>&1) -join "`n"
        if ($LASTEXITCODE -eq 0 -or $refusal -notmatch 'Refusing to write built-in editor-only SFX') {
            throw "Runtime assets/ packaging guard did not fire: $refusal"
        }
        if (Test-Path -LiteralPath $probe) { throw 'Packaging guard created a directory under assets/' }

        [ordered]@{
            ok = $true; ownership = $sources.Count; interpreter = $vmCount; native = $nativeCount
            recipes = 24; wavs = 24; bakedBytes = [long]$lineA.bytes; bakeDigest = $digestA
            synthHash = [long]$synth1.hash; synthSha256 = $synthSha1
            peaksBuckets = 32; validateBuiltIn = $validBuiltIn.clips; assetsRefusal = $true
        } | ConvertTo-Json -Compress
    } finally {
        Close-BeRunCache $lease
    }
} finally {
    Pop-Location
}
