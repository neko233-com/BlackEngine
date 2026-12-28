#requires -Version 7.7
# Build the trusted game entry against validated model data, never project code.
param([Parameter(Mandatory)][string]$Project,[string[]]$Options=@(),[switch]$SpineOnly)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
if(!$IsMacOS -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'Arm64'){
    throw 'The presenter arena requires Apple Silicon macOS'
}
. "$PSScriptRoot/wang.ps1"
. "$PSScriptRoot/resolve-gui.ps1"
$engine=Split-Path $PSScriptRoot
$game=(Get-Item -LiteralPath $Project).FullName
if(!$SpineOnly){
    $state=& "$PSScriptRoot/live2d-package.ps1" -Action resolve -Project $game
    if(!$state.enabled -or !$state.model){throw 'Choose a model with be package enable PROJECT live2d --model assets/hero/hero.model3.json'}
}elseif(![IO.File]::Exists("$game/spine.scene.json")){throw 'Use be spine import PROJECT FILE first'}
$mode='play';$dest='';$limit=0;$cycle=0;$spine=$false;$voice='';$width=1280;$height=720;$benchmark=$false
$seen=[Collections.Generic.HashSet[string]]::new()
for($i=0;$i -lt $Options.Count;$i+=2){
    $flag=$Options[$i]
    if($i+1 -ge $Options.Count -or !$seen.Add($flag)){throw "Missing or duplicate option $flag"}
    $v=$Options[$i+1]
    switch -CaseSensitive ($flag){
        {$_ -cin '--verify','--export'} {
            if($dest){throw 'Choose one output mode'}
            $mode=$flag.Substring(2)
            $dest=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($v)
            if([IO.Path]::Exists($dest) -or ![IO.Directory]::Exists((Split-Path $dest))){throw 'Expected a new output folder'}
        }
        '--start' {if($v -cnotin 'live2d','spine'){throw 'Use live2d or spine'};$spine=$v -ceq 'spine'}
        '--size' {
            if($v -notin '1280x720','1600x900','1920x1080'){throw 'Expected 1280x720, 1600x900 or 1920x1080'}
            $width=[int]$v.Split('x')[0];$height=[int]$v.Split('x')[1]
        }
        '--voice' {
            $item=Get-Item -LiteralPath $v -Force
            if($item.PSIsContainer -or $item.LinkType -or $item.Extension -ine '.wav' -or $item.Length -gt 64MB){throw 'Expected a local PCM16 WAV up to 64 MiB'}
            $voice=$item.FullName
        }
        '--frames' {if($v -cnotmatch '^[1-9][0-9]{0,4}$'){throw 'Expected 1..99999 frames'};$limit=[int]$v}
        '--benchmark' {if($v -cnotmatch '^[1-9][0-9]{1,4}$'){throw 'Expected 10..99999 benchmark frames'};$limit=[int]$v;$benchmark=$true}
        '--cycle' {if($v -cnotmatch '^[1-9][0-9]{0,4}$'){throw 'Expected 1..99999 frames'};$cycle=[int]$v}
        default {throw "Unknown presenter option $flag"}
    }
}
if($mode -eq 'verify' -and $seen.Count -ne 1){throw 'Verification uses a fixed replay'}
if($benchmark -and ($mode -ne 'play' -or $seen.Contains('--frames') -or $seen.Contains('--size'))){throw 'Benchmark runs at 1920x1080 with its own frame count'}
if($mode -eq 'verify'){$limit=360;$cycle=90}
$cfg=[ordered]@{capture=$mode -eq 'verify';benchmark=$benchmark;frames=$limit;cycle=$cycle;spine=$spine;voice=[bool]$voice;width=$width;height=$height}
if($SpineOnly){
    if($seen.Contains('--start') -and !$spine){throw 'Choose be live2d arena for a mixed session'}
    $cfg.spine=$true;$cfg.spineOnly=$true
}else{$sdk=& "$PSScriptRoot/live2d-runtime.ps1" -Target native}
$compiler=Get-Wang
$store=if(Get-BeInstalledBundle){Get-BeInstalledData}else{$engine}
$run=New-BeRunCache
try{
    $scene=[IO.Directory]::CreateDirectory("$($run.FullName)/game").FullName
    $cfg.importedSpine=[IO.File]::Exists("$game/spine.scene.json")
    if($cfg.importedSpine){
        $null=& "$PSScriptRoot/spine.ps1" -Project $game -Action stage -Stage "$scene/spine"
    }
    if(!$SpineOnly){$null=& "$PSScriptRoot/live2d-asset.ps1" -Project $game -Asset $state.model -WebStage $scene}
    $atlas=Get-Item -LiteralPath "$game/assets/sprites.png" -Force
    if($atlas.LinkType -or $atlas.Length -gt 4MB -or (Get-Item -LiteralPath "$game/assets" -Force).LinkType){throw 'Expected a regular sprite atlas'}
    [IO.File]::Copy($atlas.FullName,"$scene/sprites.png")
    if($voice){[IO.File]::Copy($voice,"$scene/voice.wav")}
    [IO.File]::WriteAllText("$scene/view.json",($cfg|ConvertTo-Json -Compress))
    Push-Location "$engine/editor"
    try{
        $bin=Invoke-BeBuildBin -Wang $compiler -Root "$engine/editor" -Entry src/PresenterArena.wang -OutDir "$store/build/presenter" -LockedEditor -RequireOwnership -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300 -SlotWaitSeconds 30
    }finally{Pop-Location}
    $runArgs=@()
    if(!$SpineOnly){
        if((Get-BeSha256File $sdk.library) -cne $sdk.librarySha256){throw 'Live2D runtime changed'}
        $runArgs=@($sdk.library)
    }
    if($mode -eq 'export'){
        [IO.File]::Copy($bin.Exe.FullName,"$scene/GardenPatrol")
        if($SpineOnly){
            $launch=@'
#requires -Version 7.7
$ErrorActionPreference='Stop'
Push-Location $PSScriptRoot
try { & "$PSScriptRoot/GardenPatrol";if($LASTEXITCODE){throw 'Game failed'} } finally {Pop-Location}
'@
            [IO.File]::WriteAllText("$scene/Play.ps1",$launch)
        }else{
            $lib=[IO.Path]::GetFileName($sdk.library)
            [IO.File]::Copy($sdk.library,"$scene/$lib")
            [IO.File]::Copy((Join-Path (Split-Path $sdk.library) 'LICENSE'),"$scene/PurismCore-LICENSE.txt")
            if((Get-BeSha256File "$scene/$lib") -cne $sdk.librarySha256 -or
               (Get-BeSha256File "$scene/PurismCore-LICENSE.txt") -cne $sdk.licenseSha256){throw 'Presenter runtime changed'}
            $launch=@'
#requires -Version 7.7
$ErrorActionPreference='Stop'
$lib=Join-Path $PSScriptRoot '__LIB__'
if((Get-FileHash $lib).Hash -ine '__DIGEST__'){throw 'Runtime has changed'}
Push-Location $PSScriptRoot
try {& "$PSScriptRoot/GardenPatrol" $lib;if($LASTEXITCODE){throw 'Game failed'}} finally {Pop-Location}
'@
            [IO.File]::WriteAllText("$scene/Play.ps1",$launch.Replace('__LIB__',$lib).Replace('__DIGEST__',$sdk.librarySha256))
        }
        [IO.Directory]::Move($scene,$dest)
        [ordered]@{ok=$true;output=$dest;launcher='Play.ps1'}|ConvertTo-Json -Compress
        return
    }
    Push-Location $scene
    try{
        $output=@(Invoke-BeProcess $bin.Exe.FullName $runArgs 28800 -EditorShell -SlotWaitSeconds 30|Where-Object {$_ -clike '{*'})
    }finally{Pop-Location}
    if($output.Count -ne 1){throw 'Expected a single arena result'}
    $data=$output[0]|ConvertFrom-Json -AsHashtable
    if(!$data.ok){throw 'Arena failed to present frames'}
    if($mode -eq 'verify'){
        $presented=if($SpineOnly){$data.live2d -eq 0 -and $data.spine -eq 4}else{$data.live2d -eq 2 -and $data.spine -eq 2 -and $data.switches -eq 3}
        if($data.frames -ne 360 -or !$presented -or
            $data.hits -lt 1 -or $data.bounces -lt 1 -or $data.particles -lt 100 -or $data.peakParticles -gt 512 -or
            $data.peakShots -gt 160){throw 'Arena replay invariant failed'}
        $images=[IO.Directory]::CreateDirectory("$($run.FullName)/proof").FullName
        $hashes=[Collections.Generic.HashSet[string]]::new()
        foreach($n in 0..3){
            $image="$scene/style$n.png"
            if(!$hashes.Add((Get-BeSha256File $image))){throw 'Duplicate shader output'}
            [IO.File]::Move($image,"$images/style$n.png")
        }
        [IO.Directory]::Move($images,$dest)
        $data.output=$dest;$data.images=$hashes.Count
    }elseif($data.ms -gt 0){$data.fps=[math]::Round($data.frames*1000/$data.ms,2)}
    $data|ConvertTo-Json -Compress
}finally{Close-BeRunCache $run}
