#requires -Version 7.7
# Real CC0 model, https://github.com/Speykious/arch-chan. Opt-in test only.
# Input data stays in the disposable fixture. No third-party model ships.
param([string]$SampleRoot,[switch]$FetchSample,[string]$Evidence)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
if([bool]$SampleRoot -eq $FetchSample.IsPresent){throw 'Use -SampleRoot PATH_TO_LIVE2D_DIRECTORY or -FetchSample'}
$engine=Split-Path $PSScriptRoot
$be="$PSScriptRoot/be.ps1"
$lease=New-BeRunCache
try{
    $game=$lease.FullName
    [IO.File]::WriteAllText("$game/blackengine.project.json",'{"format":"blackengine.project/1","name":"BE test"}')
    [IO.File]::WriteAllText("$game/wang.toml","[package]`nname = `"native-check`"`nversion = `"1.0.0`"`nentry = `"src/main.wang`"`n")
    $files=[ordered]@{
        'Arch Chan Model0.cdi3.json'='7ac92cf1c3d5ee0f3bc6b0dc09a0c2054e8fdcec33ad585fd76d5b12c7385f22'
        'Arch Chan Model0.physics3.json'='80c0f805f02d42830c7ea9181e17f83cd719032f5b3feccb76169f558e11280d'
        'Mouse.exp3.json'='6e5399f25f112ed3232ea3e759cdc4a00765969ffd1b8ac5e7563af5783fbc15'
        'arch chan model0.model3.json'='5c81770840211eeff4d80312a1a77a8bdb707a3ab15c14d14b1453c93082c14c'
        'Arch Chan Model0.moc3'='edd79490147c4920d16dc7c80dffe3fc998db0e599c9024c884fd9d4e1041f9b'
        'Arch Chan Model0.2048/texture_00.png'='83ada01290c90713c7b6eb7f038f513756acb7156282aeeb6e997f565dfbc246'
    }
    foreach($pair in $files.GetEnumerator()){
        $to="$game/assets/arch/$($pair.Key)"
        $null=[IO.Directory]::CreateDirectory((Split-Path $to))
        if($FetchSample){
            $url='https://raw.githubusercontent.com/Speykious/arch-chan/ed43dcf7e88d56f79d2e42fecb084bf6923f44e0/Live2D/'+$pair.Key.Replace(' ','%20')
            Invoke-WebRequest -Uri $url -OutFile $to -MaximumRetryCount 2
        }else{Copy-Item -LiteralPath (Join-Path $SampleRoot $pair.Key) -Destination $to}
        if((Get-BeSha256File $to) -cne $pair.Value){throw "Unexpected sample digest for $($pair.Key)"}
    }
    $model='assets/arch/arch chan model0.model3.json'
    $null=& $be package enable $game live2d --model $model
    if(!$Evidence){$Evidence="$engine/build/shots/live2d-$([guid]::NewGuid().ToString('N'))"}
    $folder=[IO.Directory]::CreateDirectory($Evidence).FullName
    $hashes=[Collections.Generic.HashSet[string]]::new()
    foreach($angle in -25,0,25){
        $frame=& $be live2d render $game "$folder/angle-$angle.png" --param "ParamAngleX=$angle" --frames 3 |ConvertFrom-Json
        if(!$frame.ok -or $frame.frames -ne 3 -or $frame.triangles -ne 4786 -or $frame.drawables -ne 29 -or
           $frame.maskPasses -ne 3 -or $frame.submitted -lt 25 -or !$hashes.Add($frame.sha256)){throw "Invalid native pose $angle"}
    }
    $preview=& $be live2d preview $game --size 960x540 --frames 30 |ConvertFrom-Json
    if(!$preview.ok -or $preview.frames -ne 30){throw 'Native preview failed'}
    $null=& $be live2d export $game "$game/portable" --frames 4
    $player=@(& pwsh -NoProfile -File "$game/portable/Play.ps1")
    if($LASTEXITCODE -or !($player -match '"frames":4')){throw 'Offline viewer failed'}
    $null=& $be package disable $game live2d
    [ordered]@{ok=$true;evaluator=$preview.evaluator;backend=$preview.backend;triangles=$preview.triangles;maskPasses=$preview.maskPasses;
        distinctFrames=$hashes.Count;liveFrames=$preview.frames;exported=$true;folder=$folder}|ConvertTo-Json -Compress
}finally{Close-BeRunCache $lease}
