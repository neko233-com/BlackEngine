#requires -Version 7.5
# Generate two deterministic channel envelopes without opening a device.
param([switch]$Browser,[string]$BrowserExecutable)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=Split-Path $PSScriptRoot
. "$root/scripts/guard.ps1"
. "$root/scripts/wave-fixture.ps1"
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
            $nodeCmd=if ($IsWindows) { Get-Command node.exe -ErrorAction SilentlyContinue | Select-Object -First 1 } else { Get-Command node -ErrorAction SilentlyContinue | Select-Object -First 1 }
            if (!$nodeCmd) { throw 'node is required for the browser preview' }
            Invoke-BeProcess $nodeCmd.Source $browserArgs 45 | Write-Host
        }
        [pscustomobject]@{channels=$channels;hash=$full.hash;rangeHash=$part.hash} | ConvertTo-Json -Compress
    }
    $invalid=Join-Path $run.FullName 'truncated.wav'
    [IO.File]::WriteAllText($invalid,'RIFF')
    try {& "$root/scripts/preview.ps1" -Mode audio -Model $invalid -ReportLease $run;throw 'Malformed input was accepted'}
    catch {if($_.Exception.Message -notmatch 'Invalid PCM16 WAVE'){throw}}
} finally {Close-BeRunCache $run}
