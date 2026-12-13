#requires -Version 7.5
# Hardware rasterization can disagree on triangle edges. Require identical
# gameplay and report signatures separately from silhouette coverage.
param([Parameter(Mandatory)][string]$D3D12,[Parameter(Mandatory)][string]$Wgl)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest

function Read-Run([string]$Folder,[string]$Backend) {
    $r=Get-Content -LiteralPath "$Folder/report.json" -Raw | ConvertFrom-Json
    $file=Get-Item -LiteralPath "$Folder/frames.bin"
    if ($r.format -cne 'be.replay-matrix/1' -or $r.passed -isnot [bool] -or !$r.passed -or
        $r.backend -cne $Backend -or $r.template -cne 'demo3d' -or $r.count -lt 1 -or
        $r.start -lt 0 -or $r.start+$r.count -gt 131072 -or $r.summary.distinctKeys -ne $r.count -or
        $r.width -ne 320 -or $r.height -ne 240 -or $r.recordBytes -ne 96 -or
        $file.Length -ne 96*$r.count -or $r.bytes -ne $file.Length) {
        throw "Not a complete $Backend replay: $Folder"
    }
    $data=[IO.File]::ReadAllBytes($file.FullName)
    if ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($data)) -cne $r.sha256) {
        throw "Replay digest mismatch: $Folder"
    }
    return @{info=$r; bytes=$data}
}

$a=Read-Run $D3D12 d3d12
$b=Read-Run $Wgl wgl
foreach ($field in 'start','count','revision','compilerSha256') {
    if ($a.info.$field -cne $b.info.$field) { throw "Runs differ on $field" }
}
$left=$a.bytes
$right=$b.bytes
$equal=0
$peak=0
$worst=$null
for ($i=0;$i -lt $a.info.count;$i++) {
    $offset=96*$i
    # Key, phase and 20 pose floats. Compare bits; do not round to text.
    for ($j=$offset;$j -lt $offset+88;$j+=8) {
        if ([BitConverter]::ToUInt64($left,$j) -ne [BitConverter]::ToUInt64($right,$j)) {
            throw "Gameplay mismatch at index $($a.info.start+$i), record byte $($j-$offset)"
        }
    }
    if ([BitConverter]::ToUInt32($left,$offset+88) -eq [BitConverter]::ToUInt32($right,$offset+88)) { $equal++ }
    $delta=[Math]::Abs([BitConverter]::ToInt32($left,$offset+92)-[BitConverter]::ToInt32($right,$offset+92))
    if ($delta -gt $peak) { $peak=$delta; $worst=$a.info.start+$i }
}
if ($peak*1000 -gt 320*240) { throw "Coverage differs by $peak pixels at index $worst" }
[pscustomobject]@{
    format='be.replay-parity/1';start=$a.info.start;count=$a.info.count;revision=$a.info.revision
    gameplayMatches=$a.info.count;equalRgbSignatures=$equal;maxCoverageDelta=$peak;worstIndex=$worst
    d3d12Sha256=$a.info.sha256;wglSha256=$b.info.sha256;passed=$true
}
