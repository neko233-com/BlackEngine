#requires -Version 7.7
# Generate two deterministic channel envelopes without opening a device.
param([switch]$Browser,[string]$BrowserExecutable)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=Split-Path $PSScriptRoot
. "$root/scripts/guard.ps1"
function Write-WaveFixture([string]$Path,[int]$Channels){
    $rate=48000
    $length=$rate*$Channels*2
    $writer=[IO.BinaryWriter]::new([IO.File]::Open($Path,'CreateNew','Write','None'))
    try {
        $writer.Write([Text.Encoding]::ASCII.GetBytes('RIFF'))
        $writer.Write([int](36+$length))
        $writer.Write([Text.Encoding]::ASCII.GetBytes('WAVEfmt '))
        $writer.Write([int]16)
        $writer.Write([int16]1)
        $writer.Write([int16]$Channels)
        $writer.Write([int]$rate)
        $writer.Write([int]$length)
        $writer.Write([int16](2*$Channels))
        $writer.Write([int16]16)
        $writer.Write([Text.Encoding]::ASCII.GetBytes('data'))
        $writer.Write([int]$length)
        for($i=0;$i -lt $rate;$i++){
            $angle=2*[Math]::PI*$i/$rate
            $writer.Write([int16](24000*[Math]::Sin($angle*220)*[Math]::Cos($angle*3)))
            if($Channels -eq 2){$writer.Write([int16](16000*[Math]::Sin($angle*330)*[Math]::Sin($angle*5)))}
        }
    } finally {$writer.Dispose()}
}
$run=New-BeRunCache
try {
    foreach($channels in 1,2){
        $path=Join-Path $run.FullName "audio sample '$channels.wav"
        Write-WaveFixture $path $channels
        $lines=@(& "$root/scripts/preview.ps1" -Mode audio -Model $path -Commands @('capture','seek=250','span=100') -JsonLines -ReportLease $run)
        if($lines.Count -ne 2){throw 'Expected two captures'}
        $full=$lines[0] | ConvertFrom-Json
        $part=$lines[1] | ConvertFrom-Json
        if($full.mode -ne 'audio' -or $full.channels -ne $channels -or $full.frames -ne 48000 -or
            $full.first -ne 0 -or $full.end -ne 48000 -or $part.first -ne 12000 -or $part.end -ne 16800 -or
            $full.peakLeft -lt 23900 -or $full.peakLeft -gt 24000 -or $full.hash -eq $part.hash -or
            ($channels -eq 2 -and ($full.peakRight -lt 15900 -or $full.peakRight -gt 16000)) -or
            ($channels -eq 1 -and $full.PSObject.Properties.Name -contains 'peakRight') -or
            $part.sourceSha256 -ne (Get-FileHash -LiteralPath $path).Hash -or
            !$part.command.Contains("''$channels.wav' seek=250 span=100 capture")){
            throw "Audio inspection failed for $channels channels"
        }
        if($Browser){
            $browserArgs=@("$root/web/verify-wave-preview.mjs",$full.path,$path)
            if($BrowserExecutable){$browserArgs+=$BrowserExecutable}
            Invoke-BeProcess (Get-Command node.exe).Source $browserArgs 45 | Write-Host
        }
        [pscustomobject]@{channels=$channels;hash=$full.hash;rangeHash=$part.hash} | ConvertTo-Json -Compress
    }
    $invalid=Join-Path $run.FullName 'truncated.wav'
    [IO.File]::WriteAllText($invalid,'RIFF')
    try {& "$root/scripts/preview.ps1" -Mode audio -Model $invalid -ReportLease $run;throw 'Malformed input was accepted'}
    catch {if($_.Exception.Message -notmatch 'Invalid PCM16 WAVE'){throw}}
} finally {Close-BeRunCache $run}
