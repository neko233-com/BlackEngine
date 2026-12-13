# Dot-sourced by probe.ps1. This exercises the actual window input path and
# XAudio2 processing, always with a per-source gain of zero. No output capture.
function New-TestBank([string]$Path, [int[]]$Frames) {
    $writer = [IO.BinaryWriter]::new([IO.File]::Create($Path))
    try {
        $writer.Write([Text.Encoding]::ASCII.GetBytes('BAK1'))
        $writer.Write(48000)
        $writer.Write($Frames.Count)
        for ($i=0; $i -lt $Frames.Count; ++$i) {
            $writer.Write($i+1)
            $writer.Write($Frames[$i])
            $period = 80+20*$i+10*$Frames.Count
            for ($j=0; $j -lt $Frames[$i]; ++$j) {
                $sample = [int16](2000*[Math]::Sin((2*[Math]::PI/$period)*$j))
                $writer.Write($sample)
                $writer.Write([int16](-$sample))
            }
        }
    } finally { $writer.Dispose() }
}
function Get-CueHash([byte[]]$Bytes, [int]$Offset) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $length = [BitConverter]::ToInt32($Bytes,$Offset+4)*4
        return [Convert]::ToHexString($sha.ComputeHash($Bytes,$Offset+8,$length))
    } finally { $sha.Dispose() }
}
function Test-Input([string]$Tag,[char]$Key,[string]$Image=$textured) {
    if ((Read-Frame $Tag ([byte]$Key)) -ne $Image) { throw "Audio input changed graphics: $Tag" }
}
$bankPath = "$cache/active.beaudio"
$primaryPath = "$profileRoot/two.beaudio"
$soloPath = "$profileRoot/solo.beaudio"
# Two chunks (262144 + 1036 bytes). Also used by the BE4 interruption check.
New-TestBank $primaryPath @(60000,5788)
New-TestBank $soloPath @(96000)
$bank1 = (Get-FileHash $primaryPath).Hash
$bank2 = (Get-FileHash $soloPath).Hash
$two = [IO.File]::ReadAllBytes($primaryPath)
$primary = Get-CueHash $two 12
$secondary = Get-CueHash $two (20+60000*4)
$solo = Get-CueHash ([IO.File]::ReadAllBytes($soloPath)) 12
$audioArgs = @{ Audio=$true; PublicKey="$profileRoot/audio-key.der"; Cache=$cache }
$signer = [Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
try {
    [IO.File]::WriteAllBytes($audioArgs.PublicKey,$signer.ExportSubjectPublicKeyInfo())
    & "$PSScriptRoot/../publish-player.ps1" -Signer $signer -Version 1 -Audio $primaryPath -OutDir "$profileRoot/audio1"
    & "$PSScriptRoot/../publish-player.ps1" -Signer $signer -Version 2 -Audio $soloPath -OutDir "$profileRoot/audio2"
} finally { $signer.Dispose() }

Start-Probe
if ((Read-Frame 'audio-start' 0) -ne $textured) { throw 'Independent BE3 lost' }
Test-Input 'audio-focus' A
Test-Input 'audio-embedded' S
Test-Input 'audio-unfocus' F
Test-Input 'audio-refocus' A
& $updater @audioArgs -SourceDir "$profileRoot/audio1"
Test-Input 'audio-secondary-mouse' R
Test-Input 'audio-secondary-key' '2'
Test-Input 'audio-primary-key' S
& $updater @audioArgs -SourceDir "$profileRoot/audio2"
Test-Input 'audio-primary-mouse' L
Test-Input 'audio-complete' W
Test-Input 'audio-secondary-missing' '2'
$stale = $false
try { & $updater @audioArgs -SourceDir "$profileRoot/audio1" }
catch { if ($_.Exception.Message -notmatch 'Stale') { throw }; $stale = $true }
if (!$stale -or (Get-FileHash $bankPath).Hash -ne $bank2) { throw 'Stale BE5 displaced the new bank' }
foreach ($bad in 'magic','rate','count','first','duplicate','zero','oversize','partial','trailing') {
    $bytes = $two.Clone()
    switch ($bad) {
        magic { $bytes[0]=0 }
        rate { $bytes[4]=0 }
        count { $bytes[8]=65 }
        first { $bytes[12]=2 }
        duplicate { $bytes[20+60000*4]=1 }
        zero { [BitConverter]::GetBytes(0).CopyTo($bytes,16) }
        oversize { [BitConverter]::GetBytes(480001).CopyTo($bytes,16) }
        partial { [Array]::Resize[byte]([ref]$bytes,$bytes.Length-4) }
        trailing { [Array]::Resize[byte]([ref]$bytes,$bytes.Length+4) }
    }
    [IO.File]::WriteAllBytes("$bankPath.tmp",$bytes)
    [IO.File]::Move("$bankPath.tmp",$bankPath,$true)
    if ((Read-Frame "audio-invalid-$bad") -ne $textured) { throw "Bad bank changed GPU state: $bad" }
}
1..9 | ForEach-Object { Test-Input "audio-overlap-$_" L }
Test-Input 'audio-suspend' F
Test-Input 'audio-background-input' L
Remove-Item -LiteralPath $bankPath
if ((Read-Frame 'audio-reset') -ne $textured) { throw 'Bank reset changed GPU state' }
Stop-Probe 2 | Tee-Object -FilePath "$dir/renderer.txt" -Append
$expectedBase = if ($BaseAudio) {
    $embeddedCue = Get-CueHash ([IO.File]::ReadAllBytes($BaseAudio)) 12
    "BE5 play cue=1 gain=0 frames=\d+ pcm=$embeddedCue"
} else { 'BE5 missing cue=1' }
$progress = [regex]::Match($playerLog,"(?s)BE5 live cue=1 samples=(\d+) pcm=$primary.*BE5 bank=$bank2.*BE5 live cue=1 samples=(\d+) pcm=$primary")
if (!$progress.Success -or [int]$progress.Groups[2].Value -le [int]$progress.Groups[1].Value) {
    throw 'Previously playing PCM did not progress after switching banks'
}
if ($playerLog -notmatch $expectedBase -or $playerLog -notmatch 'BE5 XAudio2 master channels=[1-9]\d* rate=[1-9]' -or
    [regex]::Matches($playerLog,"BE5 play cue=2 gain=0 frames=5788 pcm=$secondary").Count -ne 2 -or
    $playerLog -notmatch "(?s)BE5 play cue=1 gain=0 frames=60000 pcm=$primary.*BE5 bank=$bank2.*BE5 live cue=1 samples=[1-9]\d* pcm=$primary.*BE5 done cue=1 samples=\d+ pcm=$primary" -or
    $playerLog -notmatch "BE5 done cue=1 samples=\d+ pcm=$solo" -or
    [regex]::Matches($playerLog,"BE5 play cue=1 gain=0 frames=96000 pcm=$solo").Count -ne 9 -or
    $playerLog -notmatch 'BE5 missing cue=2' -or $playerLog -notmatch 'BE5 suspend stopped=8' -or
    [regex]::Matches($playerLog,'BE5 bank=').Count -ne 4 -or
    $playerLog -notmatch "(?s)BE5 bank=$baseBank.*BE5 bank=$bank1.*BE5 bank=$bank2.*BE5 bank=$baseBank") {
    throw 'XAudio2 input, PCM retention, completion, suspension, or invalid-bank checks failed'
}

& $updater @audioArgs -Offline
Start-Probe
if ((Read-Frame 'audio-offline' 0) -ne $textured) { throw 'Cold audio startup changed GPU state' }
Test-Input 'audio-offline-focus' A
Test-Input 'audio-offline-primary' S
Test-Input 'audio-offline-stop' F
Stop-Probe 2 | Tee-Object -FilePath "$dir/renderer.txt" -Append
if ($playerLog -notmatch "(?s)BE5 bank=$bank2.*BE5 live cue=1 samples=[1-9]\d* pcm=$solo.*BE5 suspend stopped=1") {
    throw 'No XAudio2 sample progress after cold restart'
}
