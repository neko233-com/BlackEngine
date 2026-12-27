#requires -Version 7.7
# Exercise the current Wang Release WBC VM through one trusted local watcher.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$guard = Join-Path (Split-Path -Parent $PSScriptRoot) 'scripts/guard.ps1'
. $guard
$wang = Get-Wang
$workspace = New-BeRunCache
$worker = $null
$log = [Collections.Generic.List[string]]::new()
$pending = [Collections.Generic.Queue[string]]::new()

function Wait-FeatureLine([string]$Pattern) {
    $timer = [Diagnostics.Stopwatch]::StartNew()
    do {
        foreach ($row in @(Receive-Job $worker)) {
            $log.Add([string]$row)
            $pending.Enqueue([string]$row)
        }
        while ($pending.Count -gt 0) {
            $match = [regex]::Match($pending.Dequeue(), $Pattern)
            if ($match.Success) { return $match }
        }
        if ($worker.State -in 'Completed', 'Failed', 'Stopped') { break }
        Start-Sleep -Milliseconds 65
    } while ($timer.Elapsed.TotalSeconds -lt 12)
    throw "WBC watcher did not report $Pattern"
}

function Build-Feature([string]$Source, [string]$Archive) {
    [IO.File]::WriteAllText((Join-Path $workspace.FullName 'src/main.wang'), $Source)
    $bin = "$Archive-bin"
    Push-Location -LiteralPath $workspace.FullName
    try {
        Invoke-BeProcess $wang @('build-bin', '.', '--backend', 'vm', '--no-plugins', '-o', $bin) 45 -SlotWaitSeconds 25 |
            ForEach-Object { $log.Add([string]$_) }
    } finally { Pop-Location }

    # build-lib omits main. The VM executable builder includes it and writes
    # [runtime][WBC][u64 little-endian payload length][16-byte WANGBIN magic].
    $bundle = Join-Path $bin $(if ($IsWindows) { 'LiveFeatureProbe.exe' } else { 'LiveFeatureProbe' })
    $stream = [IO.File]::OpenRead($bundle)
    try {
        if ($stream.Length -le 32) { throw 'Invalid Wang VM bundle' }
        $trailer = [byte[]]::new(24)
        $stream.Position = $stream.Length - $trailer.Length
        $stream.ReadExactly($trailer)
        if ([Convert]::ToHexString($trailer, 8, 16) -cne '57414E4742494E010000000000000000') {
            throw 'Unknown Wang VM bundle trailer'
        }
        if (![BitConverter]::IsLittleEndian) { [Array]::Reverse($trailer, 0, 8) }
        $length = [BitConverter]::ToUInt64($trailer, 0)
        if ($length -lt 8 -or $length -gt 16MB -or $length -ge $stream.Length - $trailer.Length) {
            throw 'Invalid WBC payload length'
        }
        $payload = [byte[]]::new([int]$length)
        $stream.Position = $stream.Length - $trailer.Length - [long]$length
        $stream.ReadExactly($payload)
        if ([Text.Encoding]::ASCII.GetString($payload, 0, 8) -cne 'WANGWBC1') {
            throw 'Current compiler did not build a WANGWBC1 archive'
        }
        [IO.File]::WriteAllBytes($Archive, $payload)
    } finally { $stream.Dispose() }
}

function Publish-LocalCandidate([string]$Archive) {
    [IO.File]::Copy($Archive, $staged)
    [IO.File]::Move($staged, $active, $true)
}

try {
    [void][IO.Directory]::CreateDirectory((Join-Path $workspace.FullName 'src'))
    [IO.File]::WriteAllText((Join-Path $workspace.FullName 'wang.toml'), @'
[package]
name = "LiveFeatureProbe"
stable_id = "blackengine.test.live-feature"
version = "1.0.0"
entry = "src/main.wang"
'@)
    $v1 = Join-Path $workspace.FullName 'v1.wanglib'
    $incompatible = Join-Path $workspace.FullName 'incompatible.wanglib'
    $v2 = Join-Path $workspace.FullName 'v2.wanglib'
    $staged = Join-Path $workspace.FullName 'pending.wanglib'
    $active = Join-Path $workspace.FullName 'active.wanglib'

    Build-Feature @'
@WangSchema(id = "blackengine.test.feature.state", version = 1)
class State {
    @WangField(id = 1) charge: int64;
}
hot var state: State = new State { charge: 10 };

pub fn main() {
    while (state.charge < 3000) {
        state.charge += 1;
        if (state.charge % 5 == 0) { Io.Println("feature-v1 charge=" + ToString(state.charge)); }
        Time.SleepMs(20);
    }
}
'@ $v1
    Build-Feature @'
@WangSchema(id = "blackengine.test.feature.state", version = 2)
class State {
    @WangField(id = 1) charge: string;
}
hot var state: State = new State { charge: "incompatible" };

pub fn main() { Io.Println("feature-incompatible executed: " + state.charge); }
'@ $incompatible
    Build-Feature @'
@WangSchema(id = "blackengine.test.feature.state", version = 2)
class State {
    @WangField(id = 1) energy: int64;
    @WangField(id = 2) @Default(14) multiplier: int64;
}
hot var state: State = new State { energy: -1, multiplier: 91 };

pub fn main() {
    Io.Println("feature-v2 energy=" + ToString(state.energy) + " multiplier=" + ToString(state.multiplier));
}
'@ $v2
    Publish-LocalCandidate $v1

    $worker = Start-ThreadJob -ArgumentList $guard, $wang, $active -ScriptBlock {
        param($Guard, $Wang, $Archive)
        . $Guard
        Invoke-BeProcess $Wang @('run', $Archive, '--watch') 45 -SlotWaitSeconds 25
    }
    $initial = Wait-FeatureLine '^feature-v1 charge=(\d+)$'
    Publish-LocalCandidate $incompatible
    $null = Wait-FeatureLine 'E_HOT_SCHEMA_INCOMPATIBLE'
    $previous = Wait-FeatureLine '^feature-v1 charge=(\d+)$'
    if ([long]$previous.Groups[1].Value -le [long]$initial.Groups[1].Value) {
        throw 'The existing feature stopped progressing after a rejected candidate'
    }

    Publish-LocalCandidate $v2
    $upgraded = Wait-FeatureLine '^feature-v2 energy=(-?\d+) multiplier=(\d+)$'
    $energy = [long]$upgraded.Groups[1].Value
    $multiplier = [long]$upgraded.Groups[2].Value
    $null = Wait-Job $worker -Timeout 6
    foreach ($row in @(Receive-Job $worker)) { $log.Add([string]$row) }
    if ($worker.State -ne 'Completed' -or ($log -match '^feature-incompatible executed') -or
        $energy -lt [long]$previous.Groups[1].Value -or $multiplier -ne 14) {
        throw 'The WBC feature did not preserve old energy and initialize the new field after reload'
    }

    [ordered]@{
        ok = $true; mode = 'trusted-local'; archive = 'WANGWBC1'; rejected = 1
        before = [long]$initial.Groups[1].Value; afterRejection = [long]$previous.Groups[1].Value
        afterUpgrade = $energy; newField = $multiplier
        compilerSha256 = (Get-FileHash -LiteralPath $wang -Algorithm SHA256).Hash.ToLowerInvariant()
    } | ConvertTo-Json -Compress
} catch {
    throw "$($_.Exception.Message)`n$(@($log | Select-Object -Last 12) -join "`n")"
} finally {
    if ($worker) { Remove-Job $worker -Force }
    Close-BeRunCache $workspace
}
