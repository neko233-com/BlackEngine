#requires -Version 7.7
# Compile the trusted native viewer, run it on a private asset snapshot,
# or export a standalone folder. No executable is sourced from the project.
param([Parameter(Mandatory)][ValidateSet('render','preview','export','runtime')][string]$Action,
      [Parameter(Mandatory)][string]$Project,[string]$Output,[string[]]$Options=@())
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
. "$PSScriptRoot/resolve-gui.ps1"
$engine=Split-Path $PSScriptRoot
$projectDir=(Get-Item -LiteralPath $Project -Force).FullName
$state=& "$PSScriptRoot/live2d-package.ps1" -Action resolve -Project $projectDir
if(!$state.enabled){throw 'Live2D is off. Enable it explicitly with be package enable PROJECT live2d --model assets/NAME.model3.json'}
if($Action -eq 'runtime'){
    & "$PSScriptRoot/live2d-runtime.ps1" -Target native | ConvertTo-Json -Compress
    return
}
if(!$state.model){throw 'Choose a model using be package enable PROJECT live2d --model assets/NAME.model3.json'}
$render=$Action -eq 'render'
$cfg=[ordered]@{format='be.live2d-view/1';capture=$render;frames=([int]$render);width=1920;height=1080;expression='';weight=1.0;sampleMs=0;index=0;parameters=@()}
$seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
for($i=0;$i -lt $Options.Count;$i+=2){
    $flag=$Options[$i]
    if($i+1 -ge $Options.Count -or ($flag -ne '--param' -and !$seen.Add($flag))){throw "Missing or duplicate Live2D option: $flag"}
    $value=$Options[$i+1]
    switch -CaseSensitive ($flag){
        '--param' {
            if($value -cnotmatch '\A([^=\x00-\x1f]{1,256})=([+-]?(?:\d+\.?\d*|\.\d+)(?:[Ee][+-]?\d+)?)\z'){throw 'Expected --param ID=VALUE'}
            $name=$Matches[1];$x=[double]::Parse($Matches[2],[cultureinfo]::InvariantCulture)
            if(![double]::IsFinite($x) -or [math]::Abs($x) -gt 1000000 -or !$seen.Add("param/$name")){throw 'Invalid or repeated Live2D parameter'}
            $cfg.parameters+=@{id=$name;value=$x}
        }
        '--sample' {if($value -cnotmatch '^\d{1,8}$' -or [int]$value -gt 86400000){throw 'Expected sample milliseconds'};$cfg.sampleMs=[int]$value}
        '--frames' {if($value -cnotmatch '^[1-9]\d{0,4}$'){throw 'Expected 1..99999 frames'};$cfg.frames=[int]$value}
        '--motion' {$cfg.motion=$value}
        '--index' {if($value -cnotmatch '^\d{1,4}$'){throw 'Expected zero-based motion index'};$cfg.index=[int]$value}
        '--expression' {$cfg.expression=$value}
        '--weight' {if($value -cnotmatch '^(0(\.\d+)?|1(\.0+)?)$'){throw 'Expected weight 0..1'};$cfg.weight=[double]$value}
        '--size' {
            if($value -cnotmatch '^([1-9]\d{0,3})x([1-9]\d{0,3})$'){throw 'Expected WIDTHxHEIGHT'}
            $cfg.width=[int]$Matches[1];$cfg.height=[int]$Matches[2]
            if($cfg.width -gt 8192 -or $cfg.height -gt 8192 -or $cfg.width*$cfg.height -gt 16777216){throw 'Live2D dimensions exceed 16M pixels'}
        }
        default {throw "Unknown Live2D option: $flag"}
    }
}
if($seen.Contains('--index') -and !$cfg.Contains('motion')){throw '--index requires --motion'}
if($Action -in 'render','export'){
    if(!$Output){throw 'Expected new output path'}
    $dest=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Output)
    $parent=Get-Item -LiteralPath ([IO.Path]::GetDirectoryName($dest)) -Force
    if(!$parent.PSIsContainer -or $parent.LinkType -or [IO.Path]::Exists($dest) -or
       ($render -and [IO.Path]::GetExtension($dest) -ine '.png')){throw 'Choose a new Live2D output path under an existing folder'}
}
$runtime=& "$PSScriptRoot/live2d-runtime.ps1" -Target native
$lease=New-BeRunCache
try{
    $run=$lease.FullName
    $work=[IO.Directory]::CreateDirectory("$run/scene").FullName
    $report=& "$PSScriptRoot/live2d-asset.ps1" -Project $projectDir -Asset $state.model -SampleMs $cfg.sampleMs -WebStage $work |ConvertFrom-Json
    $wang=Get-Wang
    Push-Location "$engine/editor"
    try{
        $bin=Invoke-BeBuildBin -Wang $wang -Root "$engine/editor" -Entry src/Live2DHost.wang -OutDir "$run/bin" -LockedEditor -RequireOwnership -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300 -SlotWaitSeconds 30
    }finally{Pop-Location}
    if((Get-BeSha256File $runtime.library) -cne $runtime.librarySha256){throw 'Live2D runtime changed'}
    [IO.File]::WriteAllText("$work/view.json",($cfg|ConvertTo-Json -Depth 6 -Compress))
    if($Action -eq 'export'){
        $exe=Get-BeExecutableName 'Live2DPlayer'
        $dll=[IO.Path]::GetFileName($runtime.library)
        [IO.File]::Copy($bin.Exe.FullName,"$work/$exe")
        [IO.File]::Copy($runtime.library,"$work/$dll")
        [IO.File]::Copy((Join-Path (Split-Path $runtime.library) 'LICENSE'),"$work/PurismCore-LICENSE.txt")
        if((Get-BeSha256File "$work/$dll") -cne $runtime.librarySha256 -or
           (Get-BeSha256File "$work/PurismCore-LICENSE.txt") -cne $runtime.licenseSha256){throw 'Exported Live2D runtime changed'}
        $launcher=@'
#requires -Version 7.7
$ErrorActionPreference='Stop'
$runtime=Join-Path $PSScriptRoot '__LIB__'
if((Get-FileHash -LiteralPath $runtime).Hash -ine '__HASH__'){throw 'Live2D evaluator changed'}
Push-Location $PSScriptRoot
try{& "$PSScriptRoot/__EXE__" $runtime;if($LASTEXITCODE){throw 'Live2D Player exited with an error'}}finally{Pop-Location}
'@
        [IO.File]::WriteAllText("$work/Play.ps1",$launcher.Replace('__LIB__',$dll).Replace('__HASH__',$runtime.librarySha256).Replace('__EXE__',$exe))
        [IO.Directory]::Move($work,$dest)
        [ordered]@{format='be.live2d-export/1';ok=$true;output=$dest;platform=$runtime.platform;launcher='Play.ps1';modelSha256=$report.modelSha256}|ConvertTo-Json -Compress
        return
    }
    Push-Location $work
    try{
        $seconds=if($render){240}else{28800}
        $lines=@(Invoke-BeProcess $bin.Exe.FullName @($runtime.library) $seconds -SlotWaitSeconds 30 -EditorShell)
    }finally{Pop-Location}
    $json=@($lines|Where-Object {$_ -is [string] -and $_.StartsWith('{')})
    if($json.Count -ne 1){throw 'Expected one native Live2D report'}
    $data=$json[0]|ConvertFrom-Json -AsHashtable
    if(!$data.ok -or ($render -and $data.frames -ne $cfg.frames)){throw 'Live2D native draw failed'}
    $data.format='be.live2d-native/1';$data.evaluator=$runtime.name;$data.version=$runtime.version
    if($render){
        $data.sha256=Get-BeSha256File "$work/frame.png"
        $data.width=$cfg.width;$data.height=$cfg.height;$data.output=$dest
        [IO.File]::Copy("$work/frame.png",$dest,$false)
    }
    $data|ConvertTo-Json -Depth 5 -Compress
}finally{Close-BeRunCache $lease}
